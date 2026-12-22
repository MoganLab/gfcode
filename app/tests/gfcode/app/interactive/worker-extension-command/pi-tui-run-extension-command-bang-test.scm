;; pi-tui-run-extension-command!
;; worker 执行扩展命令：调用 handler，将结果转换为 TUI 事件；
;; 携带 session 请求时经 run-session-flow 执行并回传报告或错误。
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
;; 事件通道收到 extension_command_error / extension_command_notice /
;; extension_command_report，随后必发 agent_settled。
;; handler 抛出异常或返回非 session 请求时投递可读错误，不中断 worker。
;; session 请求携带 run-isolated 过程时，会话在该隔离窗口内执行
;; （进入/退出各调用一次，异常与降级重试同样受窗口保护）。
;; 审查上下文不写入主会话；成功时仅将格式化报告持久化，供后续修复读取。
;; 无展示回调的结构化结果仅通知问题数，不写入会话或发送文本报告。
;; review-no-files 优先取 message，其次 notice，二者均非字符串时回退
;; 到默认文案，避免向只接受字符串的 TUI 通知渲染投递 #f。

(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii path)
  (liii tempfile)
  (liii pi ai message)
  (liii pi code core extensions)
  (liii pi code core session-manager)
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

;; 1. no-files handler：投递 notice 与 agent_settled
(let* ((chan (make-chan 16))
       (command (make-extension-command-def "/probe"
                  "probe"
                  (lambda (args ctx) (make-review-no-files "nothing to review" #f))
                ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-tui-run-extension-command! command "" '() '() #f chan)
  (let ((events (drain chan)))
    (check (car (car events)) => 'extension_command_notice)
    (check (cadr (car events)) => "nothing to review")
    (check (car (car (reverse events))) => 'agent_settled)
  ) ;let
) ;let*

;; 1b. no-files handler：message 为 #f 时回退到 notice 字段
(let* ((chan (make-chan 16))
       (command (make-extension-command-def "/probe-notice"
                  "probe-notice"
                  (lambda (args ctx) (make-review-no-files #f "no changed files"))
                ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-tui-run-extension-command! command "" '() '() #f chan)
  (let ((events (drain chan)))
    (check (car (car events)) => 'extension_command_notice)
    (check (cadr (car events)) => "no changed files")
  ) ;let
) ;let*

;; 1c. no-files handler：message 与 notice 均非字符串时回退到默认文案
(let* ((chan (make-chan 16))
       (command (make-extension-command-def "/probe-empty"
                  "probe-empty"
                  (lambda (args ctx) (make-review-no-files #f #f))
                ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-tui-run-extension-command! command "" '() '() #f chan)
  (let ((events (drain chan)))
    (check (car (car events)) => 'extension_command_notice)
    (check (cadr (car events)) => "No changed files found to review.")
  ) ;let
) ;let*

;; 1d. no-files handler：message 与 notice 同时为字符串时优先 message
(let* ((chan (make-chan 16))
       (command (make-extension-command-def "/probe-both"
                  "probe-both"
                  (lambda (args ctx) (make-review-no-files "the message" "the notice"))
                ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-tui-run-extension-command! command "" '() '() #f chan)
  (let ((events (drain chan)))
    (check (cadr (car events)) => "the message")
  ) ;let
) ;let*

;; 2. handler 抛异常：投递可读错误而非崩溃
(let* ((chan (make-chan 16))
       (command (make-extension-command-def "/boom"
                  "boom"
                  (lambda (args ctx) (error 'value-error "bad args"))
                ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-tui-run-extension-command! command "" '() '() #f chan)
  (let ((events (drain chan)))
    (check (car (car events)) => 'extension_command_error)
    (check (car (car (reverse events))) => 'agent_settled)
  ) ;let
) ;let*

;; 3. 非 session 请求返回值（如旧占位字符串）：投递错误而非静默丢弃
(let* ((chan (make-chan 16))
       (command (make-extension-command-def "/legacy"
                  "legacy"
                  (lambda (args ctx) "not-a-request")
                ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-tui-run-extension-command! command "" '() '() #f chan)
  (check (car (car (drain chan))) => 'extension_command_error)
) ;let*

;; 4. session 请求：session-timeout=-1 立即错误结算，投递错误与 agent_settled
(let* ((chan (make-chan 16))
       (sfile (path->string (path-join (path-temp-dir) "pi-ext-cmd-test.jsonl")))
       (command
         (make-extension-command-def "/review"
           "review"
           (lambda (args ctx)
             (make-review-session-request '((session-timeout . -1)
                                            (no-skills . #t))
               (list (cons 'tools '())
                 (cons 'provider "google")
                 (cons 'config-dir (path->string (path-temp-dir)))
               ) ;list
               "review this"
               (lambda (msgs) (make-review-ok "report-text"))
               #f
               #f
               '()
               '()
             ) ;make-review-session-request
           ) ;lambda
         ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-tui-run-extension-command! command "" '() '() sfile chan)
  (let ((events (drain chan)))
    (check (car (car (reverse events))) => 'agent_settled)
    ;; 超时错误经事件流（error）与结算回调（ok 空报告）两条路径均可上屏，
    ;; 这里只验证命令链路完整结算且无未捕获异常
    (check-true
      (let loop
        ((rest events))
        (cond ((null? rest) #f)
              ((memq (car (car rest)) '(extension_command_error extension_command_report)) #t)
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;check-true
  ) ;let
) ;let*

;; 5. retry 结算：on-finish 返回 status=retry 时 worker 再跑一次只读 session，
;;    降级结算不再重试；两次均失败时投递错误
(let* ((chan (make-chan 32))
       (sfile (path->string (path-join (path-temp-dir) "pi-ext-cmd-retry-test.jsonl")))
       (command
         (make-extension-command-def "/review"
           "review"
           ;; handler 与 on-finish 在 worker 内同一次求值，用 let 绑定
           ;; 捕获 fallback-runner，避免跨闭包引用外层环境
           (lambda (args ctx)
             (let ((runner (cdr (assoc 'fallback-runner ctx))))
               (make-review-session-request '((session-timeout . -1)
                                              (no-skills . #t))
                 (list (cons 'tools '())
                   (cons 'provider "google")
                   (cons 'config-dir (path->string (path-temp-dir)))
                 ) ;list
                 "structured"
                 (lambda (msgs)
                   (runner "fallback prompt" (lambda (msgs2) (make-review-ok "fallback-report")))
                 ) ;lambda
                 #f
                 #f
                 '()
                 '()
               ) ;make-review-session-request
             ) ;let
           ) ;lambda
         ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-tui-run-extension-command! command "" '() '() sfile chan)
  (let ((events (drain chan)))
    (check-true
      (let loop
        ((rest events))
        (cond ((null? rest) #f)
              ((and (eq? (car (car rest)) 'extension_command_report)
                 (equal? (cadr (car rest)) "fallback-report")
               ) ;and
               #t
              ) ;
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;check-true
    (check (car (car (reverse events))) => 'agent_settled)
  ) ;let
) ;let*

;; 6. session 请求携带 run-isolated 窗口：会话必须在窗口内执行，
;;    进入/退出各一次（含 fallback 重试），不再被 ctx 缺省窗口吞掉
(let* ((chan (make-chan 32))
       (enter-count 0)
       (exit-count 0)
       (presented #f)
       (present (lambda (items) (set! presented (list exit-count items))))
       (command
         (make-extension-command-def "/isolated"
           "isolated"
           (lambda (args ctx)
             (make-review-session-request '((session-timeout . -1)
                                            (no-skills . #t))
               (list (cons 'tools '())
                 (cons 'provider "google")
                 (cons 'config-dir (path->string (path-temp-dir)))
               ) ;list
               "review this"
               (lambda (msgs) (make-review-ok '(finding) present))
               (lambda (thunk)
                 (dynamic-wind (lambda () (set! enter-count (+ enter-count 1)))
                   thunk
                   (lambda () (set! exit-count (+ exit-count 1)))
                 ) ;dynamic-wind
               ) ;lambda
               #f
               '()
               '()
             ) ;make-review-session-request
           ) ;lambda
         ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-tui-run-extension-command! command "" '() '() #f chan)
  (let ((events (drain chan)))
    ;; 隔离窗口进入/退出各恰好一次
    (check enter-count => 1)
    (check exit-count => 1)
    (check presented => '(1 (finding)))
    (check (assq 'extension_command_report events) => #f)
    (check (car (car (reverse events))) => 'agent_settled)
  ) ;let
) ;let*

;; 7. 回归：审查提示词不能污染主会话，只有最终报告进入后续修复的上下文
(let* ((chan (make-chan 16))
       (sfile (path->string (path-join (path-temp-dir) "pi-ext-cmd-clean-context-test.jsonl"))
       ) ;sfile
       (report "Review report: fix the validation error.")
       (request-fn (lambda (provider config messages system-prompt tools on-event timeout)
                     (pi-assistant-message '()
                       :stop-reason   "error"
                       :error-message "stop after isolation"
                     ) ;pi-assistant-message
                   ) ;lambda
       ) ;request-fn
       (command
         (make-extension-command-def "/review"
           "review"
           (lambda (args ctx)
             (make-review-session-request '((session-timeout . -1)
                                            (no-skills . #t))
               (list (cons 'tools '())
                 (cons 'provider "google")
                 (cons 'config-dir (path->string (path-temp-dir)))
                 (cons 'request-fn request-fn)
               ) ;list
               "Do not modify the original workspace. Review the following files."
               (lambda (msgs) (make-review-error "stop after isolation"))
               #f
               #f
               '()
               '()
             ) ;make-review-session-request
           ) ;lambda
         ) ;make-extension-command-def
       ) ;command
      ) ;
  (when (file-exists? sfile)
    (delete-file sfile)
  ) ;when
  (pi-tui-run-extension-command! command "" '() '() sfile chan)
  (let ((events (drain chan))
        (history (if (file-exists? sfile) (read-session-history sfile) '()))
       ) ;
    (check (car (car (reverse events))) => 'agent_settled)
    (check history => '())
  ) ;let
  (when (file-exists? sfile)
    (delete-file sfile)
  ) ;when
) ;let*

(define (run-review-result result sfile)
  (define chan (make-chan 16))
  (define (request-fn provider config messages system-prompt tools on-event timeout)
    (pi-assistant-message (list (pi-text-block "{\"findings\":[]}")))
  ) ;define
  (define (handler args ctx)
    (make-review-session-request '((no-session . #t) (no-skills . #t))
      (list (cons 'tools '())
        (cons 'provider "google")
        (cons 'config-dir (path->string (path-temp-dir)))
        (cons 'request-fn request-fn)
      ) ;list
      "Do not modify the original workspace. Review the following files."
      (lambda (msgs) result)
      #f
      #f
      '()
      '()
    ) ;make-review-session-request
  ) ;define
  (pi-tui-run-extension-command! (make-extension-command-def "/review" "review" handler)
    ""
    '()
    '()
    sfile
    chan
  ) ;pi-tui-run-extension-command!
  (drain chan)
) ;define

(let* ((sfile (path->string (path-join (path-temp-dir) "pi-ext-cmd-report-context-test.jsonl")
              ) ;path->string
       ) ;sfile
       (report "Review report: fix the validation error.")
      ) ;
  (when (file-exists? sfile)
    (delete-file sfile)
  ) ;when
  (let* ((events (run-review-result (make-review-ok report) sfile))
         (history (if (file-exists? sfile) (read-session-history sfile) '()))
        ) ;
    (check-true
      (pair?
        (filter
          (lambda (ev)
            (and (eq? (car ev) 'extension_command_report) (equal? (cadr ev) report))
          ) ;lambda
          events
        ) ;filter
      ) ;pair?
    ) ;check-true
    (check (length history) => 1)
    (when (pair? history)
      (check (cdr (assoc "role" (car history))) => "assistant")
      (check
        (cdr
          (assoc "text" (car (cdr (assoc "content" (car history)))))
        ) ;cdr
        =>
        report
      ) ;check
    ) ;when
  ) ;let*
  (when (file-exists? sfile)
    (delete-file sfile)
  ) ;when
) ;let*

(let* ((presented #f)
       (result (make-review-ok "report-text" (lambda (text) (set! presented text))))
       (events (run-review-result result #f))
      ) ;
  (check presented => "report-text")
  (check (assq 'extension_command_report events) => #f)
) ;let*

(define (check-without-presenter sfile)
  (define (check-findings findings notice)
    (let ((events (run-review-result (make-review-ok findings) sfile)))
      (check (assq 'extension_command_error events) => #f)
      (check (assq 'extension_command_report events) => #f)
      (check (assq 'extension_command_notice events)
        =>
        (list 'extension_command_notice notice)
      ) ;check
      (check (car (reverse events)) => '(agent_settled #f))
    ) ;let
  ) ;define
  (check-findings '(finding) "Review preview unavailable. Findings: 1")
  (check-findings '() "Review preview unavailable. Findings: 0")
  (when sfile
    (check (path-read-text sfile) => "")
  ) ;when
) ;define

(check-without-presenter #f)
(with-temp-file check-without-presenter)

;; 8. auto-review emit-report 校验：runner 报告非字符串 payload 或未知
;;    kind 时转为可读的 extension_command_error，而非向只接受字符串的
;;    TUI 渲染投递 #f / 结构体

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
