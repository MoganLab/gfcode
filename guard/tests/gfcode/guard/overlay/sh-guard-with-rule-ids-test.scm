;; sh-guard-with-rule-ids
;; 在 thunk 执行期间临时叠加一组内置规则 rule-id，结束后自动恢复。
;;
;; 语法
;; ----
;; (sh-guard-with-rule-ids rule-ids thunk)
;;
;; 参数
;; ----
;; rule-ids : list?
;; 要叠加的内置规则库 rule-id 字符串列表。
;;
;; thunk : procedure?
;; 无参过程，在叠加层开启期间执行。
;;
;; 返回值
;; ----
;; any?
;; 返回 thunk 的返回值；thunk 抛异常时异常继续上抛，叠加层仍然恢复。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base) (liii check) (gfcode guard overlay))
(check-set-mode! 'report-failed)

(check (sh-guard-overlay-rule-ids) => '())

;; 正常返回：返回 thunk 结果并恢复叠加层。
(check (sh-guard-with-rule-ids '("block.bash.rm") (lambda () 42)) => 42)
(check (sh-guard-overlay-rule-ids) => '())

;; 嵌套：内层退出后恢复外层。
(sh-guard-with-rule-ids '("outer")
  (lambda ()
    (sh-guard-with-rule-ids '("inner")
      (lambda () (check (sh-guard-overlay-rule-ids) => '("inner" "outer")))
    ) ;sh-guard-with-rule-ids
    (check (sh-guard-overlay-rule-ids) => '("outer"))
  ) ;lambda
) ;sh-guard-with-rule-ids

;; 异常：叠加层仍然恢复。
(check-catch 'sh-guard-overlay-test-error
  (sh-guard-with-rule-ids '("block.bash.rm")
    (lambda () (error 'sh-guard-overlay-test-error "boom"))
  ) ;sh-guard-with-rule-ids
) ;check-catch
(check (sh-guard-overlay-rule-ids) => '())

(check-report)
