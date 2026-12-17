;; pi-request-with-overflow-recovery
;; 测试服务端上下文溢出后的单次压缩恢复。
;;
;; 语法
;; ----
;; (pi-request-with-overflow-recovery request-fn compaction context-box)
;;
;; 参数
;; ----
;; request-fn 为请求过程，compaction 含 overflow-compactor，context-box 接收新投影。
;;
;; 返回值
;; ----
;; 返回最多重试一次的请求过程。摘要失败时返回首次的原始超限响应。

(import (liii check) (liii pi ai message) (liii pi agent compaction-recovery))
(check-set-mode! 'report-failed)

(define OVERFLOW
  (pi-assistant-message '()
    :stop-reason   "error"
    :error-message "HTTP 400: input too large"
    :error-code    "context_length_exceeded"
  ) ;pi-assistant-message
) ;define

(let* ((calls 0)
       (original (list (pi-user-message "question")))
       (smaller (list (pi-user-message "summary") (pi-user-message "question")))
       (context-box (vector #f))
       (request (lambda (provider config msgs system-prompt tools on-event timeout)
                  (set! calls (+ calls 1))
                  (if (= calls 1) OVERFLOW (pi-assistant-message "answer"))
                ) ;lambda
       ) ;request
       (compactor (lambda (msgs) smaller))
       (wrapped (pi-request-with-overflow-recovery request
                  (list (cons 'overflow-compactor compactor))
                  context-box
                ) ;pi-request-with-overflow-recovery
       ) ;wrapped
       (response (wrapped "google" '() original "system" '() #f 30))
      ) ;
  (check (pi-assistant-message-content response) => "answer")
  (check calls => 2)
  (check (vector-ref context-box 0) => smaller)
) ;let*

(let* ((calls 0)
       (context-box (vector #f))
       (request (lambda args (set! calls (+ calls 1)) OVERFLOW))
       (wrapped
         (pi-request-with-overflow-recovery request
           (list (cons 'overflow-compactor (lambda (msgs) (error "summary failed"))))
           context-box
         ) ;pi-request-with-overflow-recovery
       ) ;wrapped
       (response (wrapped "google" '() '() "system" '() #f 30))
      ) ;
  (check (pi-assistant-message-error-message response)
    =>
    "HTTP 400: input too large"
  ) ;check
  (check calls => 1)
  (check (vector-ref context-box 0) => #f)
) ;let*

(let* ((calls 0)
       (context-box (vector #f))
       (wrapped
         (pi-request-with-overflow-recovery (lambda args (set! calls (+ calls 1)) OVERFLOW)
           #f
           context-box
         ) ;pi-request-with-overflow-recovery
       ) ;wrapped
       (response (wrapped "google" '() '() "system" '() #f 30))
      ) ;
  (check (pi-assistant-message-error-code response) => "context_length_exceeded")
  (check calls => 1)
  (check (vector-ref context-box 0) => #f)
) ;let*

(let* ((calls 0)
       (context-box (vector #f))
       (wrapped
         (pi-request-with-overflow-recovery (lambda args (set! calls (+ calls 1)) OVERFLOW)
           (list
             (cons 'overflow-compactor (lambda (msgs) (list (pi-user-message "compacted"))))
           ) ;list
           context-box
         ) ;pi-request-with-overflow-recovery
       ) ;wrapped
       (response (wrapped "google" '() (list (pi-user-message "question")) "system" '() #f 30)
       ) ;response
      ) ;
  (check (pi-assistant-message-error-code response) => "context_length_exceeded")
  (check calls => 2)
  (check (pi-user-message-content (car (vector-ref context-box 0)))
    =>
    "compacted"
  ) ;check
) ;let*

(let* ((calls 0)
       (request (lambda args
                  (set! calls (+ calls 1))
                  (pi-assistant-message '()
                    :stop-reason   "error"
                    :error-message "context_length_exceeded"
                  ) ;pi-assistant-message
                ) ;lambda
       ) ;request
       (wrapped
         (pi-request-with-overflow-recovery request
           (list (cons 'overflow-compactor (lambda (msgs) '(should-not-run))))
           (vector #f)
         ) ;pi-request-with-overflow-recovery
       ) ;wrapped
       (response (wrapped "google" '() '() "system" '() #f 30))
      ) ;
  (check (pi-assistant-message-error-message response)
    =>
    "context_length_exceeded"
  ) ;check
  (check calls => 1)
) ;let*

(check-report)
