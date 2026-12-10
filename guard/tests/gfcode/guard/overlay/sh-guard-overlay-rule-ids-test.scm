;; sh-guard-overlay-rule-ids
;; 返回当前生效的临时叠加 rule-id 列表。
;;
;; 语法
;; ----
;; (sh-guard-overlay-rule-ids)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; list?
;; 叠加栈内全部 rule-id 字符串：内层（后开启）优先，重复 id 只保留最内层一次；
;; 没有叠加层时返回空列表。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base) (liii check) (gfcode guard overlay))
(check-set-mode! 'report-failed)

(check (sh-guard-overlay-rule-ids) => '())

(sh-guard-with-rule-ids '("a" "b")
  (lambda ()
    (check (sh-guard-overlay-rule-ids) => '("a" "b"))
    (sh-guard-with-rule-ids '("b" "c")
      (lambda () (check (sh-guard-overlay-rule-ids) => '("b" "c" "a")))
    ) ;sh-guard-with-rule-ids
    (check (sh-guard-overlay-rule-ids) => '("a" "b"))
  ) ;lambda
) ;sh-guard-with-rule-ids

(check (sh-guard-overlay-rule-ids) => '())

(check-report)
