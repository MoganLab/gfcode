;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; OpenAI Responses API 流式请求实现：
;; - 流式 SSE 事件（response.output_text.delta 等）经 stream-parse 映射为内部事件
;; - 复用 openai-completions stream 的重试 / key 轮换 / 空闲超时 / 用户中止骨架
;; - 终态事件（response.completed/incomplete/failed/error）后停止解析
(define-library (liii pi ai api openai-responses stream)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii json)
    (liii pi ai interruptible-http)
    (liii pi ai abort)
    (liii pi ai config model-metadata)
    (liii pi ai config runtime)
    (liii pi ai api openai-extra-headers)
    (liii pi ai api request-headers)
    (liii pi ai time)
    (liii pi ai retry)
    (liii pi ai limits)
    (liii pi ai log)
    (liii pi ai keyring)
    (liii pi ai message)
    (liii pi ai api endpoint-query)
    (liii pi ai api openai-responses core)
    (liii pi ai api openai-responses msg)
    (liii pi ai api openai-responses thinking)
    (liii pi ai api openai-responses request)
    (liii pi ai api openai-responses stream-parse)
    (liii pi ai api openai-responses stream-state)
  ) ;import
  (export responses-request-stream)
  (begin

    (define (%resp-field resp key)
      (cond ((procedure? resp) (resp key))
            ((hash-table? resp) (resp key))
            ((pair? resp) (cdr (or (assoc key resp) '(#f . #f))))
            (else #f)
      ) ;cond
    ) ;define

    (define (%build-stream-cb stream-state on-event on-failure effective-idle
              on-idle on-abort err-acc
            ) ;%build-stream-cb
      (let* ((last-act (pi-current-monotonic-seconds))
             (decoder (make-responses-stream-decoder stream-state on-event on-failure))
            ) ;
        (lambda (chunk)
          (let ((now (pi-current-monotonic-seconds)))
            (cond ((pi-aborted?) (on-abort) #f)
                  ((and effective-idle (> (- now last-act) effective-idle)) (on-idle) #f)
                  (else (vector-set! err-acc 0 (string-append (vector-ref err-acc 0) chunk))
                    (set! last-act now)
                    (decoder chunk)
                    #t
                  ) ;else
            ) ;cond
          ) ;let
        ) ;lambda
      ) ;let*
    ) ;define

    (define* (%finalize-stream stream-state provider model-id (aborted? #f) (error-code #f))
      (pi-assistant-message (responses-stream-state-blocks stream-state)
        :stop-reason
        (if aborted? "aborted" (responses-stream-state-stop-reason stream-state))
        :usage (responses-stream-state-usage stream-state)
        :error-message
        (and (not aborted?) (responses-stream-state-error-message stream-state))
        :error-code (and (not aborted?) error-code)
        :provider   provider
        :model      model-id
        :api        "openai-responses"
      ) ;pi-assistant-message
    ) ;define*

    (define (%make-idle-timeout-error eff-idle provider model-id)
      (pi-assistant-message '()
        :stop-reason "error"
        :usage       (responses-map-usage '())
        :error-message
        (string-append "OpenAI Responses stream idle timeout after "
          (number->string eff-idle)
          " seconds"
        ) ;string-append
        :provider provider
        :model    model-id
        :api      "openai-responses"
      ) ;pi-assistant-message
    ) ;define

    ;; 日志只收录限长的标识符；服务端的自由文本可能包含用户内容或认证信息。
    (define (%log-id value)
      (cond ((not (string? value)) "-")
            ((or (> (string-length value) 128) (string-starts? value "sk-")) "[redacted]")
            ((string-every
               (lambda (c)
                 (or (char-alphabetic? c) (char-numeric? c) (memv c '(#\_ #\-
                                                                      #\. #\/
                                                                      #\:)))
               ) ;lambda
               value
             ) ;string-every
             value
            ) ;
            (else "[redacted]")
      ) ;cond
    ) ;define

    (define (%failure-summary provider model event code kind id)
      (pyfmt "responses-stream-error status=200 provider=%(provider)s model=%(model)s event=%(event)s code=%(code)s type=%(kind)s response_id=%(id)s"
        :provider (%log-id provider)
        :model    (%log-id model)
        :event    event
        :code     (%log-id code)
        :kind     (%log-id kind)
        :id       (%log-id id)
      ) ;pyfmt
    ) ;define

    (define (%retry-failure? failure code emitted? attempt budget body provider)
      (let ((retry? (and (equal? code "middleware_failed")
                      (not emitted?)
                      (<= attempt budget)
                      (not (pi-usage-limit-error? 200 body provider))
                    ) ;and
            ) ;retry?
           ) ;
        (pi-log-error! (string-append failure
                         " attempt="
                         (number->string attempt)
                         " emitted="
                         (if emitted? "yes" "no")
                         " retry="
                         (if retry? "yes" "no")
                       ) ;string-append
        ) ;pi-log-error!
        retry?
      ) ;let
    ) ;define

    (define (%wait-retry resp status attempt budget base-delay max-delay)
      (let* ((ra-sec (pi-parse-retry-after (pi-extract-retry-after resp)))
             (delay-sec (pi-calc-retry-delay attempt base-delay max-delay ra-sec))
            ) ;
        (pi-log-retry status attempt budget delay-sec ra-sec)
        (pi-abort-wait delay-sec)
      ) ;let*
    ) ;define

    (define (%stream-error-body resp err-acc)
      (let ((acc-body (vector-ref err-acc 0)) (resp-body (or (%resp-field resp 'text) "")))
        (cond
         ((and (string? acc-body) (not (string-null? acc-body))) acc-body)
         ((and (string? resp-body) (not (string-null? resp-body))) resp-body)
         (else "")
        ) ;cond
      ) ;let
    ) ;define

    (define (%make-stream-error status resp err-acc provider model-id)
      (let* ((resp-err (or (%resp-field resp 'reason) (%resp-field resp 'error) ""))
             (err-text (if (string? resp-err) (string-trim resp-err) ""))
             (body (%stream-error-body resp err-acc))
             (limit (pi-usage-limit-error? status body provider))
             (overflow? (pi-context-overflow? "openai-responses" status body))
             (parsed-body (extract-responses-stream-error-message body))
             (display-body (or parsed-body body))
             (err-msg
               (cond
                ((and limit (string? (pi-usage-limit-error-message limit provider)))
                 (pi-usage-limit-error-message limit provider)
                ) ;
                ((and (zero? status) (not (string-null? err-text)))
                 (if (string-starts? err-text "Request timed out")
                   err-text
                   (string-append "Request failed: " err-text)
                 ) ;if
                ) ;
                ((not (string-null? display-body))
                 (string-append "HTTP " (number->string status) ": " display-body)
                ) ;
                (else (string-append "HTTP " (number->string status) " stream error"))
               ) ;cond
             ) ;err-msg
            ) ;
        (pi-assistant-message '()
          :stop-reason   "error"
          :error-code    (and overflow? "context_length_exceeded")
          :usage         (responses-map-usage '())
          :error-message err-msg
          :provider      provider
          :model         model-id
          :api           "openai-responses"
        ) ;pi-assistant-message
      ) ;let*
    ) ;define

    (define (%post-stream url req-json-str headers proxy-alist cb progress timeout eff-idle)
      (catch #t
        (lambda ()
          (pi-stream-post url req-json-str headers proxy-alist cb progress
            timeout eff-idle
          ) ;pi-stream-post
        ) ;lambda
        (lambda (tag . args)
          (if (eq? tag 'http-client-timeout-error)
            (let ((msg (string-append "Request timed out after " (number->string timeout) "s")))
              (list (cons 'status-code 0)
                (cons 'reason msg)
                (cons 'text "")
                (cons 'timeout #t)
                (cons 'timeout-sec timeout)
              ) ;list
            ) ;let
            (let ((err-msg (if (pair? args) (car args) "Network error")))
              (list (cons 'status-code 0) (cons 'reason err-msg) (cons 'text ""))
            ) ;let
          ) ;if
        ) ;lambda
      ) ;catch
    ) ;define

    (define (%init-responses-stream-state)
      (make-responses-stream-state '() #f (responses-map-usage '()) "stop" #f '())
    ) ;define

    (define (%run-stream-loop config model-id url req-json-str proxy-alist on-ev
              timeout opt-retry eff-idle
            ) ;%run-stream-loop
      (let* ((settings (pi-cfg-ref config 'settings))
             (key-rotation? (pi-key-rotation? config))
             (provider (pi-cfg-ref config 'provider))
            ) ;
        (let-values (((max-r base-delay max-delay provider-r)
                      (pi-resolve-retry-params settings opt-retry)
                     ) ;
                    ) ;
          (let loop
            ((attempt 1) (api-key (pi-request-api-key config)))
            (let* ((extra-hdrs (pi-openai-extra-headers provider config settings))
                   (base-headers (responses-build-headers api-key
                                   extra-hdrs
                                   (pi-cfg-ref config 'session-id)
                                   provider
                                   url
                                 ) ;responses-build-headers
                   ) ;base-headers
                   (headers (pi-apply-provider-headers provider model-id base-headers))
                   (stream-state (%init-responses-stream-state))
                   (idle-timed-out? #f)
                   (emitted? #f)
                   (aborted? #f)
                   (wrapped-on-ev (if (procedure? on-ev) (lambda (ev) (set! emitted? #t) (on-ev ev)) #f)
                   ) ;wrapped-on-ev
                   (failure #f)
                   (failure-code #f)
                   (err-acc (vector ""))
                   (cb
                     (%build-stream-cb stream-state
                       wrapped-on-ev
                       (lambda (event code kind id pending-tools?)
                         (set! failure (%failure-summary provider model-id event code kind id))
                         (set! failure-code code)
                         ;; 没有事件回调时也不能重放已有内容或工具的请求。
                         (set! emitted?
                           (or emitted?
                             pending-tools?
                             (pair? (responses-stream-state-blocks stream-state))
                           ) ;or
                         ) ;set!
                       ) ;lambda
                       eff-idle
                       (lambda () (set! idle-timed-out? #t))
                       (lambda () (set! aborted? #t))
                       err-acc
                     ) ;%build-stream-cb
                   ) ;cb
                   (progress
                     (lambda (dlt dln ult uln) (if (pi-aborted?) (begin (set! aborted? #t) #f) #t))
                   ) ;progress
                   (resp (%post-stream url req-json-str headers proxy-alist cb progress timeout eff-idle)
                   ) ;resp
                   (status (or (%resp-field resp 'status-code) 0))
                  ) ;
              (when
                (and (not aborted?)
                  (not (pi-aborted?))
                  (or idle-timed-out? (not (= status 200)))
                ) ;and
                (pi-log-http-error! status
                  (%stream-error-body resp err-acc)
                  (list (cons 'provider provider)
                    (cons 'model (pi-cfg-ref config 'model-id))
                    (cons 'url (string-append "POST " url))
                    (cons 'attempt attempt)
                    (cons 'max-attempts provider-r)
                    (cons 'retryable
                      (responses-is-retriable-error? status
                        (%stream-error-body resp err-acc)
                        provider
                      ) ;responses-is-retriable-error?
                    ) ;cons
                  ) ;list
                ) ;pi-log-http-error!
              ) ;when
              (cond ((or aborted? (pi-aborted?))
                     (%finalize-stream stream-state provider model-id #t)
                    ) ;
                    (idle-timed-out? (%make-idle-timeout-error eff-idle provider model-id))
                    ((and (= status 200) failure)
                     (if (%retry-failure? failure
                           failure-code
                           emitted?
                           attempt
                           provider-r
                           (%stream-error-body resp err-acc)
                           provider
                         ) ;%retry-failure?
                       (begin
                         (%wait-retry resp failure-code attempt provider-r base-delay max-delay)
                         (if (pi-aborted?)
                           (%finalize-stream stream-state provider model-id #t)
                           (loop (+ attempt 1) api-key)
                         ) ;if
                       ) ;begin
                       (%finalize-stream stream-state provider model-id #f failure-code)
                     ) ;if
                    ) ;
                    ((and (pi-usage-limit-error? status (%stream-error-body resp err-acc) provider)
                       (not key-rotation?)
                     ) ;and
                     (%make-stream-error status resp err-acc provider model-id)
                    ) ;
                    ((and key-rotation? (not emitted?) (or (= status 429) (= status 403)))
                     (let ((next (pi-rotate-api-key! config api-key status)))
                       (if (eq? next 'exhausted)
                         (%make-stream-error status resp err-acc provider model-id)
                         (loop 1 next)
                       ) ;if
                     ) ;let
                    ) ;
                    ((responses-is-retriable-error? status
                       (%stream-error-body resp err-acc)
                       provider
                     ) ;responses-is-retriable-error?
                     (if (<= attempt provider-r)
                       (let ((retry-status (if (%resp-field resp 'timeout) (%resp-field resp 'reason) status)
                             ) ;retry-status
                            ) ;
                         (%wait-retry resp retry-status attempt provider-r base-delay max-delay)
                         (loop (+ attempt 1) api-key)
                       ) ;let
                       (%make-stream-error status resp err-acc provider model-id)
                     ) ;if
                    ) ;
                    ((or (zero? status) (not (= status 200)))
                     (%make-stream-error status resp err-acc provider model-id)
                    ) ;
                    (else (%finalize-stream stream-state provider model-id))
              ) ;cond
            ) ;let*
          ) ;let
        ) ;let-values
      ) ;let*
    ) ;define

    (define* (responses-request-stream config
               messages
               (system-instruction #f)
               (tool-names #f)
               (on-event #f)
               (timeout 300)
               (opt-retry #f)
               (idle-timeout #f)
             ) ;responses-request-stream
      (let* ((model-id (pi-cfg-ref config 'model-id))
             (model-meta (pi-cfg-ref config 'model-meta))
             (proxy-url (pi-cfg-ref config 'proxy-url))
             (base-url
               (cond ((pi-model-metadata? model-meta) (pi-model-metadata-base-url model-meta))
                     ((pair? model-meta)
                      (cdr (or (assoc 'base-url model-meta)
                             (assoc "base-url" model-meta)
                             '(#f . "https://api.openai.com/v1")
                           ) ;or
                      ) ;cdr
                     ) ;
                     (else "https://api.openai.com/v1")
               ) ;cond
             ) ;base-url
             (max-tokens
               (cond ((pi-model-metadata? model-meta)
                      (or (pi-model-metadata-max-tokens model-meta) 8192)
                     ) ;
                     ((pair? model-meta)
                      (cdr (or (assoc 'max-tokens model-meta) (assoc "max-tokens" model-meta) '(#f
                                                                                                . 8192))
                      ) ;cdr
                     ) ;
                     (else 8192)
               ) ;cond
             ) ;max-tokens
             (url (pi-endpoint-with-model-query (responses-build-endpoint base-url)
                    (pi-cfg-ref config 'provider)
                    model-id
                  ) ;pi-endpoint-with-model-query
             ) ;url
             (eff-tool-names (or tool-names (pi-cfg-ref config 'tools '())))
             (tool-resolver (or (pi-cfg-ref config 'tool-resolver) (lambda (name) #f)))
             (tool-decls (responses-build-tool-declarations-from-names eff-tool-names tool-resolver)
             ) ;tool-decls
             (prompt-cache-key (responses-resolve-prompt-cache-key base-url (pi-cfg-ref config 'session-id))
             ) ;prompt-cache-key
             (openai-msgs (responses-build-messages messages system-instruction))
             (req-body (responses-build-request-body model-id
                         openai-msgs
                         #t
                         tool-decls
                         max-tokens
                         prompt-cache-key
                         (pi-cfg-ref config 'thinking-level)
                         (responses-resolve-model-entry (pi-cfg-ref config 'models-store '())
                           (pi-cfg-ref config 'provider)
                           model-id
                         ) ;responses-resolve-model-entry
                       ) ;responses-build-request-body
             ) ;req-body
             (req-json-str (json->string req-body))
             (proxy-alist (responses-build-proxy-alist proxy-url))
             (eff-idle (or idle-timeout timeout))
            ) ;
        (%run-stream-loop config model-id url req-json-str proxy-alist on-event
          timeout opt-retry eff-idle
        ) ;%run-stream-loop
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
