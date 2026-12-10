;; sh-guard-pop-rule-ids!
;; 弹出最近压入的一层临时叠加 rule-id；空栈时保持为空，不抛异常。
;;
;; 语法
;; ----
;; (sh-guard-pop-rule-ids!)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 未指定（副作用：叠加栈弹出一层；空栈时不变）。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base) (liii check) (gfcode guard overlay))
(check-set-mode! 'report-failed)

(check (sh-guard-overlay-rule-ids) => '())

(sh-guard-push-rule-ids! '("block.bash.rm" "block.edit.inside-workspace"))
(check (sh-guard-overlay-rule-ids)
  =>
  '("block.bash.rm" "block.edit.inside-workspace")
) ;check

(sh-guard-pop-rule-ids!)
(check (sh-guard-overlay-rule-ids) => '())

;; 空栈弹出保持为空。
(sh-guard-pop-rule-ids!)
(check (sh-guard-overlay-rule-ids) => '())

(check-report)
