;; pi-plan-push-guard-policy!
;; pi-plan-pop-guard-policy!
;; 规划态只读叠加层：进入 planning 态时叠加“工作区内禁止 edit / write”
;; 两条内置规则，离开时恢复；与 code-review 的只读约束对齐。
;;
;; 语法
;; ----
;; (pi-plan-push-guard-policy!)
;; (pi-plan-pop-guard-policy!)
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; ----
;; unspecified
;; push 叠加只读规则、pop 恢复原叠加层；guard 叠加层为全局栈，
;; 规则来自 guard 内置规则库，不落盘任何文件，也不改写三层配置。

(import (scheme base)
  (liii check)
  (gfcode plan-mode policy)
  (gfcode guard overlay)
) ;import

(check-set-mode! 'report-failed)

;; 初始无叠加层。
(check (sh-guard-overlay-rule-ids) => '())

;; push 后恰好叠加两条只读规则。
(pi-plan-push-guard-policy!)
(check (sh-guard-overlay-rule-ids) => pi-plan-readonly-rule-ids)

;; pop 后恢复。
(pi-plan-pop-guard-policy!)
(check (sh-guard-overlay-rule-ids) => '())

(check-report)
