;; plan-complete?
;; 判断助手输出是否声明整个计划已完成。
;;
;; 语法
;; ----
;; (plan-complete? text)
;;
;; 参数
;; ----
;; text : string
;; 助手输出文本。
;;
;; 返回值
;; ----
;; boolean
;; 文本含 "plan is done"、"all steps are complete" 等措辞时为 #t；否定句不为 #t。

(import (scheme base) (liii check) (gfcode plan-mode rules))
(check-set-mode! 'report-failed)
(check (plan-complete? "All steps are done.") => #t)
(check (plan-complete? "The plan is not complete") => #f)
(check (plan-complete? "Every step is finished.") => #t)
(check (plan-complete? #f) => #f)

(check-report)
