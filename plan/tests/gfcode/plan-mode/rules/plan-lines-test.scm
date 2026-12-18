;; plan-lines
;; 从助手输出中提取最后一个有效计划的编号步骤文本。
;;
;; 语法
;; ----
;; (plan-lines text)
;;
;; 参数
;; ----
;; text : string
;; 助手输出文本。
;;
;; 返回值
;; ----
;; list
;; 最后一个 `Plan:` 之后的编号步骤文本列表；无计划或非文本输入返回空列表。

(import (scheme base) (liii check) (gfcode plan-mode rules))
(check-set-mode! 'report-failed)
(check (plan-lines "Plan:\n1. Old draft\n**Plan:**\n1. Inspect the file\n2) Run the tests\nPlan:"
       ) ;plan-lines
  =>
  '("Inspect the file" "Run the tests")
) ;check
(check (plan-lines #f) => '())
(check (plan-lines "No plan here.") => '())

(check-report)
