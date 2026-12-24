;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 进程内轻量预检：使用 pi-request-provider 发起单次非流式探测请求。
;; 避免子进程开销，不读写主会话，不加载工具与技能，失败统一追加到按天日志。
(define-library (liii pi code all-in-one probe)
  (import (scheme base)
    (scheme char)
    (liii list)
    (liii path)
    (liii string)
    (liii pi ai dispatch)
    (liii pi ai message)
    (liii pi ai config retry)
    (liii pi ai config settings)
    (liii pi ai config model-metadata)
    (liii pi agent tools)
    (liii pi code all-in-one alarm)
    (liii pi code all-in-one types)
    (liii pi code cli args query)
    (liii pi code config)
  ) ;import
  (export pi-probe-node)
  (export pi-probe-prompt pi-probe-max-tokens-metadata pi-probe-retry-config)
  (export pi-probe-error-code)
  (begin

    (define pi-probe-prompt "ping")

    (define %probe-max-tokens 16)

    (define (pi-probe-max-tokens-metadata meta)
      (if (pi-model-metadata? meta)
        (pi-model-metadata (pi-model-metadata-id meta)
          (pi-model-metadata-name meta)
          (pi-model-metadata-provider meta)
          (pi-model-metadata-base-url meta)
          (pi-model-metadata-context-window meta)
          %probe-max-tokens
          (pi-model-metadata-matched? meta)
        ) ;pi-model-metadata
        meta
      ) ;if
    ) ;define

    (define (pi-probe-retry-config settings)
      (let* ((retry (and (pi-settings? settings) (pi-settings-retry settings)))
             (valid? (and retry (pi-retry-config? retry)))
             (enabled? (if valid? (pi-retry-config-enabled retry) #t))
             (base (if valid? (pi-retry-config-base-delay-ms retry) #f))
             (eff-base (if (and (number? base) (> base 0)) (min base 2000) 2000))
            ) ;
        (if enabled?
          (list (cons 'enabled #t)
            (cons 'max-retries 3)
            (cons 'base-delay-ms eff-base)
            (cons 'max-agent-delay-ms 10000)
          ) ;list
          (list (cons 'enabled #f))
        ) ;if
      ) ;let*
    ) ;define

    (define (%http-code message start)
      (let loop
        ((i start) (digits '()))
        (if (and (< i (string-length message)) (char-numeric? (string-ref message i)))
          (loop (+ i 1) (cons (string-ref message i) digits))
          (if (pair? digits) (string->number (list->string (reverse digits))) 'error)
        ) ;if
      ) ;let
    ) ;define

    (define (pi-probe-error-code message)
      (cond ((number? message) message)
            ((symbol? message) message)
            ((string? message)
             (let ((pos (string-position "HTTP " message)))
               (cond (pos (%http-code message (+ pos 5)))
                     ((or (string-contains? (string-downcase message) "timeout")
                        (string-contains? (string-downcase message) "timed out")
                      ) ;or
                      'timeout
                     ) ;
                     (else 'error)
               ) ;cond
             ) ;let
            ) ;
            (else 'error)
      ) ;cond
    ) ;define

    (define (%failure code message)
      (list code message)
    ) ;define

    (define (%probe-node-config node dir-str)
      (let* ((parsed (make-pi-cli-args
                       :provider       (chain-node-provider node)
                       :model          (chain-node-model node)
                       :thinking-level (chain-node-thinking-level node)
                       :no-tools       #t
                     ) ;make-pi-cli-args
             ) ;parsed
             (cfg (resolve-pi-config parsed (list (cons "PI_CODING_AGENT_DIR" dir-str))))
             (meta (pi-cfg-ref cfg 'model-meta))
             (base-url
               (cond ((pi-model-metadata? meta) (pi-model-metadata-base-url meta))
                     ((pair? meta) (cdr (or (assoc 'base-url meta) '(#f . #f))))
                     (else #f)
               ) ;cond
             ) ;base-url
             (probe-meta (if (pi-model-metadata? meta)
                           (pi-model-metadata (pi-model-metadata-id meta)
                             (pi-model-metadata-name meta)
                             (pi-model-metadata-provider meta)
                             (or base-url "")
                             (pi-model-metadata-context-window meta)
                             %probe-max-tokens
                             (pi-model-metadata-matched? meta)
                           ) ;pi-model-metadata
                           (pi-model-metadata "" "" "" (or base-url "") #f %probe-max-tokens #t)
                         ) ;if
             ) ;probe-meta
            ) ;
        (pi-cfg-set cfg 'model-meta probe-meta)
      ) ;let*
    ) ;define

    (define (%nonempty-response-text resp)
      (let ((text (extract-assistant-text resp)))
        (and (string? text) (not (string-null? (string-trim-both text))))
      ) ;let
    ) ;define

    (define (%network-error-code message)
      (if
        (and (string? message)
          (or (string-contains? (string-downcase message) "request failed:")
            (string-contains? (string-downcase message) "network error")
          ) ;or
        ) ;and
        (if (or (string-contains? (string-downcase message) "timeout")
              (string-contains? (string-downcase message) "timed out")
            ) ;or
          'timeout
          'network
        ) ;if
        'error
      ) ;if
    ) ;define

    (define (%assistant-probe-failure resp)
      (let ((stop (pi-assistant-message-stop-reason resp))
            (err-msg (pi-assistant-message-error-message resp))
           ) ;
        (cond
         ((equal? stop "error")
          (%failure
            (let ((code (pi-probe-error-code (or err-msg "error"))))
              (if (and (or (eqv? code 0) (eq? code 'error)) (string? err-msg))
                (%network-error-code err-msg)
                code
              ) ;if
            ) ;let
            (or err-msg "probe request error")
          ) ;%failure
         ) ;
         ((equal? stop "aborted")
          (%failure 'timeout
            (if (and (string? err-msg) (not (string-null? err-msg)))
              err-msg
              "probe request timeout"
            ) ;if
          ) ;%failure
         ) ;
         (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (%probe-response-failure resp)
      (cond ((pi-assistant-message? resp) (%assistant-probe-failure resp))
            ((and (string? resp) (not (string-null? (string-trim-both resp)))) #f)
            ((string? resp) (%failure 'empty-response "probe returned no text"))
            ((boolean? resp) (if resp #f (%failure 'error "probe returned false")))
            ((and (pair? resp) (%nonempty-response-text resp)) #f)
            ((pair? resp) (%failure 'empty-response "probe returned no text"))
            (else (%failure 'error "probe returned unexpected response"))
      ) ;cond
    ) ;define

    (define (%request-exception-failure tag args)
      (let* ((detail
               (if (pair? args)
                 (let ((d (car args)))
                   (if (string? d) d (object->string d))
                 ) ;let
                 (object->string tag)
               ) ;if
             ) ;detail
             (parsed (pi-probe-error-code detail))
             (code (cond ((eq? tag 'pi-config-error) 'config-error)
                         ((eq? parsed 'error) 'exception)
                         (else parsed)
                   ) ;cond
             ) ;code
            ) ;
        (%failure code detail)
      ) ;let*
    ) ;define

    (define* (pi-probe-node node
               (timeout-ms 8000)
               (config-dir #f)
               (request-fn #f)
               (opt-retry #f)
             ) ;pi-probe-node
      (let* ((provider (chain-node-provider node))
             (model (chain-node-model node))
             (dir
               (if (string? config-dir)
                 config-dir
                 (path->string (or config-dir (gf-get-config-dir)))
               ) ;if
             ) ;dir
             (req (or request-fn pi-request-provider))
             (failure
               (catch #t
                 (lambda ()
                   (let* ((node-cfg (%probe-node-config node dir))
                          (msgs (list (pi-user-message pi-probe-prompt)))
                          (timeout-sec (/ timeout-ms 1000))
                          (resp (req provider node-cfg msgs #f '() timeout-sec opt-retry))
                         ) ;
                     (%probe-response-failure resp)
                   ) ;let*
                 ) ;lambda
                 (lambda (tag . args) (%request-exception-failure tag args))
               ) ;catch
             ) ;failure
            ) ;
        (when failure
          (pi-alarm-log! "FAIL" provider model (car failure) (cadr failure) dir)
        ) ;when
        (not failure)
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
