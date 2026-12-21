;; pi-app-plan-review-active?
;; 判断应用当前是否处于执行态 /plan 回看状态（只读预览或选项菜单）。
;;
;; 语法
;; ----
;; (pi-app-plan-review-active? app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; boolean?
;; 当前激活选择器为 plan-review 组件时返回 #t，否则返回 #f。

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
  (gfcode app interactive app-plan-review)
) ;import
(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32))
) ;define

(define (plan-command)
  (make-extension-command-def "/plan" "plan" (lambda args #t))
) ;define

;; 未打开回看：返回 #f
(let ((app (make-app)))
  (check-false (pi-app-plan-review-active? app))
) ;let

;; 队列忙碌且有快照：打开回看后返回 #t；预览不可取消（Esc 被忽略）
;; 仍返回 #t，Enter 进入菜单后 Esc 返回对话才恢复 #f
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-plan-snapshot-set! app '("# 计划" "Plan:"))
  (check (pi-app-try-plan-review! app (plan-command) "") => #t)
  (check-true (pi-app-plan-review-active? app))
  (pi-app-handle-input! app 'escape)
  (check-true (pi-app-plan-review-active? app))
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-plan-review-active? app))
) ;let*

(check-report)
