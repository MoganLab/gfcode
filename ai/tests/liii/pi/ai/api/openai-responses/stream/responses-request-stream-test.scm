;; responses-request-stream
;; 验证流式请求的缓存键、错误诊断和安全重试。
;;
;; 语法
;; ----
;; (responses-request-stream config messages system-instruction tool-names on-event timeout [opt-retry])
;;
;; 参数
;; ----
;; config 指向本地 Responses stub；messages 为用户消息，on-event 可为 #f。
;; opt-retry 控制是否重试、供应商预算和退避时间。
;;
;; 返回值
;; ----
;; 返回助手消息，失败详情可写入会话，只有无输出的 middleware_failed 可以重试。

(import (scheme base)
  (liii check)
  (liii subprocess)
  (liii string)
  (liii path)
  (liii tempfile)
  (liii go)
  (liii pi ai log)
  (liii pi ai abort)
  (liii pi ai retry)
  (liii pi ai message)
  (liii pi ai api openai-responses stream)
) ;import

(check-set-mode! 'report-failed)

(define (check-failures cfg)
  (define (request scenario enabled?)
    (responses-request-stream cfg
      (list (pi-user-message (string-append "failure:" scenario)))
      "sys"
      '()
      #f
      10
      `((enabled . ,enabled?) (provider-max-retries . 1) (base-delay-ms . 1))
    ) ;responses-request-stream
  ) ;define
  (define (expect-failure scenario enabled? attempt)
    (let* ((msg (request scenario enabled?))
           (saved (pi-message->json msg))
           (detail (or (assoc "errorMessage" saved) '("" . "")))
          ) ;
      (check (pi-assistant-message-stop-reason msg) => "error")
      (check-true (string-contains? (cdr detail) (string-append "resp_attempt_" attempt))
      ) ;check-true
      (check-true (string-contains? (cdr detail) "invalid stream"))
      msg
    ) ;let*
  ) ;define
  (check (pi-assistant-message-stop-reason (request "recover" #t)) => "stop")
  (let ((msg (request "context-overflow" #f)))
    (check (pi-assistant-message-stop-reason msg) => "error")
    (check (pi-assistant-message-error-code msg) => "context_length_exceeded")
  ) ;let
  (expect-failure "exhaust" #t "2")
  (expect-failure "disabled" #f "1")
  (expect-failure "other" #t "1")
  (expect-failure "reasoning" #t "1")
  (check (pi-assistant-message-content (expect-failure "tool" #t "1")) => '())
  (let ((blocks (pi-assistant-message-content (expect-failure "text" #t "1"))))
    (check (pi-text-block-text (car blocks)) => "private content")
  ) ;let
  (let* ((file (pi-log-file-path))
         (log (if (path-exists? file) (path-read-text file) ""))
        ) ;
    (for-each (lambda (part) (check-true (string-contains? log part)))
      '("responses-stream-error" "middleware_failed" "resp_attempt_2"
        "retry=yes" "retry=no" "server_error")
    ) ;for-each
    (check (string-contains? log "private content") => #f)
    (check (string-contains? log "test-key") => #f)
  ) ;let*
  ;; 在第一次重试的退避期间收到取消信号。
  (let ((ch (make-chan 1)))
    (set-pi-retry-logger! (lambda (msg) (pi-abort-arm-chan! ch) (chan-send! ch 'abort 0))
    ) ;set-pi-retry-logger!
    (check (pi-assistant-message-stop-reason (request "cancel" #t)) => "aborted")
  ) ;let
) ;define

(let* ((stub (if (file-exists? "tests/stub_responses_server.py")
               "tests/stub_responses_server.py"
               "ai/tests/stub_responses_server.py"
             ) ;if
       ) ;stub
       (server (process-spawn (list "python3" stub) :stdout 'pipe))
      ) ;
  (dynamic-wind (lambda () (pi-log-init! (make-temp-dir "gf-responses-" "")))
    (lambda ()
      (let* ((url (string-append "http://127.0.0.1:" (substring (process-read-line server) 5))
             ) ;url
             (cfg
               `((provider . "local")
                 (session-id . "stream-session")
                 (model-id . "test")
                 (model-meta (base-url . ,url))
                 (api-key . "test-key"))
             ) ;cfg
             (resp (responses-request-stream cfg (list (pi-user-message "hi")) "sys" '() #f 10)
             ) ;resp
            ) ;
        (check (cdr (assoc 'cacheRead (pi-assistant-message-usage resp))) => 6)
        (check-failures cfg)
      ) ;let*
    ) ;lambda
    (lambda ()
      (pi-abort-reset!)
      (set-pi-retry-logger! #f)
      (pi-log-reset!)
      (process-kill server)
    ) ;lambda
  ) ;dynamic-wind
) ;let*

(check-report)
