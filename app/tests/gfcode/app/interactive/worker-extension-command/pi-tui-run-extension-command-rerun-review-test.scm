;; pi-tui-run-extension-command! 重新审阅
;; 验证扩展会话请求重新审阅（present 返回 rerun-review）的执行与单次任务结算。
;;
;; 语法
;; ----
;; 运行本测试文件。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 全部断言通过。

(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii path)
  (liii pi ai message)
  (liii pi code core extensions)
  (liii pi code core extension-result)
  (gfcode app interactive worker-extension-command)
) ;import
(check-set-mode! 'report-failed)

(define (drain chan)
  (let loop
    ((acc '()))
    (let ((ev (chan-try-recv! chan #f)))
      (if ev (loop (cons ev acc)) (reverse acc))
    ) ;let
  ) ;let
) ;define

;; 重新审阅：present 返回 rerun-review 时重新调用 handler 并重跑会话，仅结算一次
(let* ((handler-calls 0)
       (present-calls 0)
       (chan (make-chan 16))
       (request-fn
         (lambda (provider config messages system-prompt tools on-event timeout)
           (pi-assistant-message (list (pi-text-block "{\"findings\":[]}")))
         ) ;lambda
       ) ;request-fn
      ) ;
  (pi-tui-run-extension-command!
    (make-extension-command-def "/review"
      "review"
      (lambda (args ctx)
        (set! handler-calls (+ handler-calls 1))
        (make-review-session-request '((no-session . #t) (no-skills . #t))
          (list (cons 'tools '())
            (cons 'provider "google")
            (cons 'config-dir (path->string (path-temp-dir)))
            (cons 'request-fn request-fn)
          ) ;list
          "review"
          (lambda (msgs)
            (make-review-ok '(finding)
              (lambda (fs)
                (set! present-calls (+ present-calls 1))
                (and (= present-calls 1) 'rerun-review)
              ) ;lambda
            ) ;make-review-ok
          ) ;lambda
          #f
          #f
          '()
          '()
        ) ;make-review-session-request
      ) ;lambda
    ) ;make-extension-command-def
    ""
    '()
    '()
    #f
    chan
  ) ;pi-tui-run-extension-command!
  (let ((events (drain chan)))
    (check handler-calls => 2)
    (check present-calls => 2)
    (check
      (length
        (filter (lambda (ev) (eq? (car ev) 'agent_settled)) events)
      ) ;length
      =>
      1
    ) ;check
    (check (car (last events)) => 'agent_settled)
  ) ;let
) ;let*

;; 重新审阅时若 handler 返回意外值，回传 extension_command_error
(let* ((chan (make-chan 16))
       (request-fn
         (lambda (provider config messages system-prompt tools on-event timeout)
           (pi-assistant-message (list (pi-text-block "{\"findings\":[]}")))
         ) ;lambda
       ) ;request-fn
       (calls 0)
      ) ;
  (pi-tui-run-extension-command!
    (make-extension-command-def "/review"
      "review"
      (lambda (args ctx)
        (set! calls (+ calls 1))
        (if (= calls 1)
          (make-review-session-request '((no-session . #t) (no-skills . #t))
            (list (cons 'tools '())
              (cons 'provider "google")
              (cons 'config-dir (path->string (path-temp-dir)))
              (cons 'request-fn request-fn)
            ) ;list
            "review"
            (lambda (msgs)
              (make-review-ok '(finding)
                (lambda (fs) 'rerun-review)
              ) ;make-review-ok
            ) ;lambda
            #f
            #f
            '()
            '()
          ) ;make-review-session-request
          #f
        ) ;if
      ) ;lambda
    ) ;make-extension-command-def
    ""
    '()
    '()
    #f
    chan
  ) ;pi-tui-run-extension-command!
  (let ((events (drain chan)))
    (check
      (any (lambda (ev)
             (and (pair? ev)
               (eq? (car ev) 'extension_command_error)
               (equal? (cadr ev) "Review returned no session request.")
             ) ;and
           ) ;lambda
        events
      ) ;any
      =>
      #t
    ) ;check
  ) ;let
) ;let*

;; 重新审阅超出最大重试次数上限时报错终止
(let* ((chan (make-chan 64))
       (request-fn
         (lambda (provider config messages system-prompt tools on-event timeout)
           (pi-assistant-message (list (pi-text-block "{\"findings\":[]}")))
         ) ;lambda
       ) ;request-fn
       (calls 0)
      ) ;
  (pi-tui-run-extension-command!
    (make-extension-command-def "/review"
      "review"
      (lambda (args ctx)
        (set! calls (+ calls 1))
        (make-review-session-request '((no-session . #t) (no-skills . #t))
          (list (cons 'tools '())
            (cons 'provider "google")
            (cons 'config-dir (path->string (path-temp-dir)))
            (cons 'request-fn request-fn)
          ) ;list
          "review"
          (lambda (msgs)
            (make-review-ok '(finding) (lambda (fs) 'rerun-review))
          ) ;lambda
          #f
          #f
          '()
          '()
        ) ;make-review-session-request
      ) ;lambda
    ) ;make-extension-command-def
    ""
    '()
    '()
    #f
    chan
  ) ;pi-tui-run-extension-command!
  (let ((events (drain chan)))
    (check calls => 51)
    (check
      (any (lambda (ev)
             (and (pair? ev)
               (eq? (car ev) 'extension_command_error)
               (equal? (cadr ev) "Review exceeded maximum rerun limit.")
             ) ;and
           ) ;lambda
        events
      ) ;any
      =>
      #t
    ) ;check
  ) ;let
) ;let*

(check-report)
