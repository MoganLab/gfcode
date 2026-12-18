;; mark-progress
;; 根据助手输出标记步骤完成情况。
;;
;; 语法
;; ----
;; (mark-progress s text final?)
;;
;; 参数
;; ----
;; s : plan-state 当前状态。
;;
;; text : string 助手输出文本。
;;
;; final? : boolean 是否为轮末最终消息，可触发整体完成判定。
;;
;; 返回值
;; ----
;; plan-state
;; 逐条步骤按 [DONE:n] 标记完成；final? 为真且文本声明整体完成时全部标记。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define exec
  (start-execution (accept-plan (toggle-plan initial-state '("read")) '("A" "B")))
) ;define
(check (map cdr (todos (mark-progress exec "[DONE:1]" #f))) => '(#t #f))
(check (map cdr (todos (mark-progress exec "[DONE:1] [DONE:1] [DONE:9]" #f)))
  =>
  '(#t #f)
) ;check
(check (map cdr (todos (mark-progress exec "All steps are done." #t)))
  =>
  '(#t #t)
) ;check

(check-report)
