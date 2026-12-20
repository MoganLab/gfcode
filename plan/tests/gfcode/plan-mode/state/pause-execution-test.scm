;; pause-execution
;; 保留计划全文及已完成步骤，重新进入规划态。
;;
;; 语法
;; ----
;; (pause-execution s)
;;
;; 参数
;; ----
;; s : plan-state 当前状态。
;;
;; 返回值
;; ----
;; plan-state 执行态返回规划态，保留原工具、步骤及全文；其他状态原样返回。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define tools '("read" "edit" "questionnaire"))

(define markdown "# 路线\nPlan:\n1. 检查\n2. 验证")

(define plan
  (accept-plan (toggle-plan initial-state tools) '("检查" "验证") markdown)
) ;define

(define running (mark-progress (start-execution plan) "[DONE:1]" #f))

(define paused (pause-execution running))
(check (planning? paused) => #t)
(check (executing? paused) => #f)
(check (saved-tools paused) => tools)
(check (plan-markdown paused) => markdown)
(check (todo-lines paused) => '("1. ✓ 检查" "2. ☐ 验证"))
(check (pause-execution initial-state) => initial-state)
(check (pause-execution paused) => paused)
(let* ((entry `(("type" . "custom")
                ("customType" . "plan-mode")
                ("data" . ,(snapshot paused)))
       ) ;entry
       (restored (restore-state (list entry) tools #f))
      ) ;
  (check (planning? restored) => #t)
  (check (snapshot (start-execution restored)) => (snapshot running))
) ;let*

(check-report)
