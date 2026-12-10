;; pi-review-with-guard-policy
;; 在审查会话窗口内开启 guard 临时叠加层：默认三层 policy 之上追加
;; “工作区内禁止 edit / write”两条内置规则，窗口结束后自动恢复。
;;
;; 语法
;; ----
;; (pi-review-with-guard-policy thunk)
;;
;; 参数
;; ----
;; thunk : procedure?
;; 无参过程，在只读叠加层开启期间执行（通常是整个审查会话）。
;;
;; 返回值
;; ----
;; any?
;; 返回 thunk 的返回值；thunk 抛异常时异常继续上抛，叠加层仍然恢复。

(import (scheme base)
  (liii check)
  (gfcode code-review policy)
  (gfcode guard overlay)
) ;import

(check-set-mode! 'report-failed)

(define readonly-ids
  '("block.edit.inside-workspace" "block.write.inside-workspace")
) ;define

;; 窗口外没有叠加层。
(check (sh-guard-overlay-rule-ids) => '())

;; 窗口内恰好叠加两条只读规则。
(check
  (pi-review-with-guard-policy (lambda () (sh-guard-overlay-rule-ids)))
  =>
  readonly-ids
) ;check

;; 窗口结束后恢复。
(check (sh-guard-overlay-rule-ids) => '())

;; 异常路径同样恢复。
(check-catch 'review-policy-test-error
  (pi-review-with-guard-policy
    (lambda () (error 'review-policy-test-error "boom"))
  ) ;pi-review-with-guard-policy
) ;check-catch
(check (sh-guard-overlay-rule-ids) => '())

(check-report)
