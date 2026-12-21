;; 空闲态即时切换 /plan、/plan --auto 投递成功后置位 plan-mode-pending：
;; 据目标模式与当前模式是否不同写入 'to-auto / 'to-plan / #f。
;; 仅在目标与当前不同时置位；重复同模式、--quit 不置位。
;; busy 控制通道路径（pi-app-try-plan-control!）不经过本逻辑，pending 保持 #f。
;;
;; 语法
;; ----
;; (pi-app-submit-extension-command! app command args)
;;
;; 参数
;; ----
;; app : pi-app? 带自定义 handler 的测试应用。
;; command : extension-command-def? 已注册的扩展命令定义。
;; args : string? 命令原始参数。
;;
;; 返回值
;; ----
;; #t；空闲态成功投递 extension_command 后置位 plan-mode-pending。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (liii pi agent queue)
  (liii pi code core extensions)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-submit)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32))
) ;define

(define (plan-command)
  (make-extension-command-def "/plan" "plan" (lambda args #t))
) ;define

(define plan-status
  "📝 plan · /plan --auto: plan and run without questions or approval · /plan --quit: exit plan mode"
) ;define

(define autoplan-status
  "📝 autoplan · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
) ;define

;; plan 态空闲提交 /plan --auto：置位 'to-auto
(let* ((app (make-app)) (q (pi-app-queue app)))
  (handle-extension-ui! app 'status "plan-mode" plan-status)
  (pi-app-submit-extension-command! app (plan-command) "--auto")
  (check (%pi-app-plan-mode-pending app) => 'to-auto)
  (check-true (pi-queue-busy? q))
) ;let*

;; autoplan 态空闲提交 /plan：置位 'to-plan
(let* ((app (make-app)) (q (pi-app-queue app)))
  (handle-extension-ui! app 'status "plan-mode" autoplan-status)
  (pi-app-submit-extension-command! app (plan-command) "")
  (check (%pi-app-plan-mode-pending app) => 'to-plan)
) ;let*

;; 重复同模式（plan 态提交 /plan 无 --auto）：不置位，pending 为 #f
(let* ((app (make-app)) (q (pi-app-queue app)))
  (handle-extension-ui! app 'status "plan-mode" plan-status)
  (pi-app-submit-extension-command! app (plan-command) "")
  (check (%pi-app-plan-mode-pending app) => #f)
) ;let*

;; autoplan 态提交 /plan --auto 重复：不置位
(let* ((app (make-app)) (q (pi-app-queue app)))
  (handle-extension-ui! app 'status "plan-mode" autoplan-status)
  (pi-app-submit-extension-command! app (plan-command) "--auto")
  (check (%pi-app-plan-mode-pending app) => #f)
) ;let*

;; --quit 不置位过渡态
(let* ((app (make-app)) (q (pi-app-queue app)))
  (handle-extension-ui! app 'status "plan-mode" plan-status)
  (pi-app-submit-extension-command! app (plan-command) "--quit")
  (check (%pi-app-plan-mode-pending app) => #f)
) ;let*

;; 非空闲（busy）时 %submit-command! 不投递也不置位 pending
(let* ((app (make-app)) (q (pi-app-queue app)))
  (handle-extension-ui! app 'status "plan-mode" plan-status)
  (pi-queue-set-busy! q)
  (pi-app-submit-extension-command! app (plan-command) "--auto")
  (check (%pi-app-plan-mode-pending app) => #f)
) ;let*

(check-report)
