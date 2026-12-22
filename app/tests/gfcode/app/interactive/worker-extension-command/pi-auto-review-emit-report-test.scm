;; pi-tui-run-extension-command! auto-review emit-report 校验
;; 驱动 %run-auto-review 内置 emit-report：runner 报告非字符串 payload
;; 或未知 kind 时转为可读的 extension_command_error，而非向只接受字符串的
;; TUI 渲染投递 #f / 结构体。
;;
;; 语法
;; ----
;; (pi-tui-run-extension-command! command args parsed cfg sfile event-chan)
;;
;; 参数
;; ----
;; command : extension-command-def?
;; 已解析的扩展命令定义。
;; args : string?
;; 命令原始参数。
;; parsed : alist?
;; worker CLI 参数。
;; cfg : alist?
;; worker 运行配置。
;; sfile : string? | #f
;; 会话文件。
;; event-chan : chan?
;; TUI 事件通道。
;;
;; 返回值
;; ----
;; unspecified
;; review/error/info kind 携带字符串 payload 时投递对应 report/notice/error
;; 事件；非字符串 payload 或未知 kind 投递 extension_command_error。

(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii pi code core extensions)
  (gfcode app interactive worker-extension-command)
  (liii pi code core extension-result)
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

(define (run-auto-report kind payload)
  (define chan (make-chan 16))
  (define (handler args ctx)
    (make-review-auto-request '()
      '()
      '()
      (lambda (thunk) (thunk))
      (lambda (session-file emit report) (report kind payload))
    ) ;make-review-auto-request
  ) ;define
  (pi-tui-run-extension-command! (make-extension-command-def "/review" "review" handler)
    ""
    '()
    '()
    #f
    chan
  ) ;pi-tui-run-extension-command!
  (drain chan)
) ;define

(let ((events (run-auto-report 'review "a report")))
  (check-true
    (pair?
      (filter
        (lambda (ev)
          (and (eq? (car ev) 'extension_command_report) (equal? (cadr ev) "a report"))
        ) ;lambda
        events
      ) ;filter
    ) ;pair?
  ) ;check-true
  (check (assq 'extension_command_error events) => #f)
) ;let

(let ((events (run-auto-report 'info "progress text")))
  (check (assq 'extension_command_notice events)
    =>
    '(extension_command_notice "progress text")
  ) ;check
  (check (assq 'extension_command_error events) => #f)
) ;let

(let ((events (run-auto-report 'error "provider down")))
  (check (assq 'extension_command_error events)
    =>
    '(extension_command_error "provider down")
  ) ;check
) ;let

(let ((events (run-auto-report 'review #f)))
  (check (assq 'extension_command_report events) => #f)
  (check-true
    (pair?
      (filter (lambda (ev) (eq? (car ev) 'extension_command_error)) events)
    ) ;pair?
  ) ;check-true
) ;let

(let ((events (run-auto-report 'info '(bad structure))))
  (check (assq 'extension_command_notice events) => #f)
  (check-true
    (pair?
      (filter (lambda (ev) (eq? (car ev) 'extension_command_error)) events)
    ) ;pair?
  ) ;check-true
) ;let

(let ((events (run-auto-report 'bogus "text")))
  (check-true
    (pair?
      (filter (lambda (ev) (eq? (car ev) 'extension_command_error)) events)
    ) ;pair?
  ) ;check-true
) ;let

(check-report)
