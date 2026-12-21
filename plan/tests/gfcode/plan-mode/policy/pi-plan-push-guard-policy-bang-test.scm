;; pi-plan-push-guard-policy!
;; 进入 planning 态时叠加“工作区内禁止 edit / write”只读规则，
;; 与 code-review 的写入约束对齐；planning 态保留 edit / write 工具，
;; 实际写入由 guard 限制在系统临时目录。叠加层为全局栈，不落盘配置。
;;
;; 语法
;; ----
;; (pi-plan-push-guard-policy!)
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; ----
;; unspecified
;; 向 guard 全局叠加层 push 两条内置只读规则。

(import (scheme base)
  (liii check)
  (gfcode plan-mode policy)
  (gfcode guard overlay)
) ;import

(check-set-mode! 'report-failed)
(check (sh-guard-overlay-rule-ids) => '())
(pi-plan-push-guard-policy!)
(check (sh-guard-overlay-rule-ids) => pi-plan-readonly-rule-ids)
(pi-plan-pop-guard-policy!)

(check-report)
