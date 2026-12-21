;; pi-app-run
;; 忙时只读预览 Esc 隔离：预览只接收 Esc，不触发全局任务中止。
;;
;; 语法
;; ----
;; (pi-app-run app)
;;
;; 参数
;; ----
;; app 使用虚拟终端、可控队列；预览经 handle-extension-ui! 安装。
;;
;; 返回值
;; ----
;; 退出时返回 #t。忙时在可取消预览按 Esc 只关闭预览、不发 abort 信号；
;; 不可取消预览（Code Review）按 Esc 时预览保持打开、任务仍运行。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (liii pi agent queue)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive app-plan-review)
  (gfcode app interactive run)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

;; 忙时在普通可取消预览按 Esc：只关闭预览，不发 abort 信号，队列仍 busy
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
       (answers (vector-ref (%pi-app-extension-ui app) 0))
      ) ;
  (pi-queue-set-busy! q)
  (handle-extension-ui! app 'preview "Release Notes" '("- fix"))
  (check-true (component? (pi-app-active-selector app)))
  ;; 主循环分发 Esc：预览应自行关闭，全局中止不被触发
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app) => #t)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #f)
  ;; 未发出 abort 信号
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  ;; 队列仍 busy（任务未被中断）
  (check-true (pi-queue-busy? q))
) ;let*

;; 忙时在不可取消预览（Code Review）按 Esc：预览保持打开、任务仍运行、
;; 再按 Enter 关闭预览，全程不发 abort
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
       (answers (vector-ref (%pi-app-extension-ui app) 0))
      ) ;
  (pi-queue-set-busy! q)
  (handle-extension-ui! app
    'preview
    "Code Review · Enter 选择修复"
    '("finding")
  ) ;handle-extension-ui!
  (check-true (component? (pi-app-active-selector app)))
  ;; Esc 被预览忽略：预览仍在，未应答
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'ctrl-c)
  ;; Enter 关闭预览
  (virtual-terminal-push-key! vt 'enter)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app) => #t)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #t)
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  (check-true (pi-queue-busy? q))
) ;let*

;; 忙时非预览选择器（如 thinking 选择器）按 Esc 仍触发全局中止（保持原行为）
(let* ((vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t) :thinking-level "medium")
       ) ;app
       (q (pi-app-queue app))
      ) ;
  (pi-app-submit! app "/thinking")
  (check-true (component? (pi-app-active-selector app)))
  (pi-queue-set-busy! q)
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app) => #t)
  ;; 选择器已关闭
  (check (pi-app-active-selector app) => #f)
  ;; busy 时非预览选择器的 Esc 仍发送 abort 信号
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => 'abort)
) ;let*

;; 忙时 /plan 回看预览忽略 Esc，Enter 进菜单，菜单 Esc 返回对话，全程不中止任务
(let* ((vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
      ) ;
  (pi-queue-set-busy! q)
  (%pi-app-plan-snapshot-set! app '("# 计划" "Plan:" "1. 步骤"))
  (pi-app-open-plan-review! app
    (list "# 计划" "Plan:" "1. 步骤")
    (lambda (choice) #t)
  ) ;pi-app-open-plan-review!
  (check-true (pi-app-plan-review-active? app))
  ;; 预览忽略 Esc/Ctrl+C
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'ctrl-c)
  ;; Enter 进入菜单，Esc 返回对话
  (virtual-terminal-push-key! vt 'enter)
  (virtual-terminal-push-key! vt 'escape)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app) => #t)
  (check-false (pi-app-plan-review-active? app))
  ;; 未发出 abort 信号，任务仍运行
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  (check-true (pi-queue-busy? q))
) ;let*

(check-report)
