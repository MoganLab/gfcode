;; step-done?
;; 判断助手输出是否标记了第 n 步完成。
;;
;; 语法
;; ----
;; (step-done? text n)
;;
;; 参数
;; ----
;; text : string
;; 助手输出文本。
;;
;; n : integer
;; 步骤序号，从 1 开始。
;;
;; 返回值
;; ----
;; boolean
;; 文本中含 "done n"、"step n done" 或 "step n is complete" 等措辞时为 #t。

(import (scheme base) (liii check) (gfcode plan-mode rules))
(check-set-mode! 'report-failed)
(check (step-done? "[DONE:1] [DONE:11]" 1) => #t)
(check (step-done? "[DONE:11]" 1) => #f)
(check (step-done? "Step 2 is finished." 2) => #t)
(check (step-done? "Step 2 is finished." 1) => #f)
(check (step-done? #f 1) => #f)

(check-report)
