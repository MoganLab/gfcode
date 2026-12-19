;; pi-plan-pop-guard-policy!
;; 离开 planning 态时恢复 guard 叠加层，撤销规划态只读约束。
;;
;; 语法
;; ----
;; (pi-plan-pop-guard-policy!)
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; ----
;; unspecified
;; 弹出叠加层，恢复到 push 之前的规则状态。

(import (scheme base)
  (liii check)
  (gfcode plan-mode policy)
  (gfcode guard overlay)
) ;import

(check-set-mode! 'report-failed)
(pi-plan-push-guard-policy!)
(check (sh-guard-overlay-rule-ids) => pi-plan-readonly-rule-ids)
(pi-plan-pop-guard-policy!)
(check (sh-guard-overlay-rule-ids) => '())

(check-report)
