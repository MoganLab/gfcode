;; pi-plan-readonly-rule-ids
;; 规划态只读叠加层的规则 id 列表。
;;
;; 语法
;; ----
;; pi-plan-readonly-rule-ids
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; ----
;; list
;; 两条内置只读规则的 id：工作区内禁止 edit 与 write。

(import (scheme base) (liii check) (gfcode plan-mode policy))
(check-set-mode! 'report-failed)
(check pi-plan-readonly-rule-ids
  =>
  '("block.edit.inside-workspace" "block.write.inside-workspace")
) ;check

(check-report)
