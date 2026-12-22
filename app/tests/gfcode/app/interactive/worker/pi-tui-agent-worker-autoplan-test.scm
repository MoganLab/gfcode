;; pi-tui-agent-worker
;; 新建 TUI 会话的首个扩展命令 `/plan --auto` 应建立规划会话，且同一会话只触发一次 session_start。
;;
;; 语法
;; ----
;; (pi-tui-agent-worker jobs events abort #f #f #f selections)
;;
;; 参数
;; ----
;; jobs, events, abort, selections : chan?
;; 分别用于投递任务、接收事件、中止和更新模型选择。
;;
;; 返回值
;; ------
;; 未指定。关闭任务通道后退出；同一会话只触发一次 session_start，
;; 自动规划阶段保留 edit / write 工具、仅排除 question，写入路径
;; 由 guard 叠加层限制在系统临时目录；规划结束后只移除规划阶段添加的只读规则。

(set! *load-path* (append '("../plan" "../guard" "plan" "guard") *load-path*))
(import (scheme base)
  (liii check)
  (liii go)
  (liii os)
  (liii tempfile)
  (liii pi ai abort)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode app interactive worker)
  (gfcode plan-mode index)
  (gfcode plan-mode policy)
  (gfcode guard overlay)
) ;import

(check-set-mode! 'report-failed)

(define (run-autoplan dir)
  (define previous (default-extension-registry))
  (define api (make-extension-api))
  (define registry (extension-api-registry api))
  (define saved (getenv "PI_CODING_AGENT_DIR"))
  (define jobs (make-chan 4))
  (define events (make-chan 32))
  (define selections (make-chan 4))
  (define starts 0)
  (define ctx #f)
  (define (get key)
   ((cdr (assq key (extension-context-extra ctx))))
  ) ;define
  (extension api)
  (pi-on! registry
    'session_start
    (lambda (payload context) (set! starts (+ starts 1)) (set! ctx context))
  ) ;pi-on!
  (chan-send! selections '("google" "gemini-3.8-flash" "low" #f))
  (chan-send! jobs '(extension_command "/plan" "--auto"))
  (chan-close! jobs)
  (dynamic-wind (lambda ()
                  (putenv "PI_CODING_AGENT_DIR" dir)
                  (set-default-extension-registry! registry)
                ) ;lambda
    (lambda ()
      (pi-tui-agent-worker jobs events (make-chan 4) #f #f #f selections)
      (check starts => 1)
      (check (chan-try-recv! events #f) => '(agent_settled #f))
      ;; 规划阶段保留 edit / write 工具（写入路径由 guard 限制），
      ;; 仅排除交互用的 question
      (check-true (pair? (member "edit" (get 'get-active-tools))))
      (check-true (pair? (member "write" (get 'get-active-tools))))
      (check (member "question" (get 'get-active-tools)) => #f)
      (check (sh-guard-overlay-rule-ids)
        =>
        (append pi-plan-readonly-rule-ids '("outer"))
      ) ;check
      (pi-emit! ctx
        'agent_end
        (list
          (cons 'messages
            (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Edit file"))
                    :stop-reason "stop"
                  ) ;pi-assistant-message
            ) ;list
          ) ;cons
        ) ;list
      ) ;pi-emit!
      (check-true (pair? (member "edit" (get 'get-active-tools))))
      (check-true (pair? (member "write" (get 'get-active-tools))))
      (check (sh-guard-overlay-rule-ids) => '("outer"))
      (chan-send! selections '("anthropic" "claude-haiku-4-5" "low" #f))
      (check (get 'get-request-model) => '("anthropic" . "claude-haiku-4-5"))
    ) ;lambda
    (lambda ()
      (pi-abort-reset!)
      (set-default-extension-registry! previous)
      (if saved (putenv "PI_CODING_AGENT_DIR" saved) (unsetenv "PI_CODING_AGENT_DIR"))
    ) ;lambda
  ) ;dynamic-wind
) ;define

(sh-guard-with-rule-ids '("outer") (lambda () (with-temp-dir run-autoplan)))

(check-report)
