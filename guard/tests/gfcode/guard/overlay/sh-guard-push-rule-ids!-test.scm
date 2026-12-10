;; sh-guard-push-rule-ids!
;; 压入一层临时叠加 rule-id；与 sh-guard-pop-rule-ids! 成对使用。
;;
;; 语法
;; ----
;; (sh-guard-push-rule-ids! rule-ids)
;;
;; 参数
;; ----
;; rule-ids : list?
;; 要叠加的内置规则库 rule-id 字符串列表。
;;
;; 返回值
;; ----
;; 未指定（副作用：叠加栈新增一层，后开启的层优先）。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base) (liii check) (gfcode guard overlay))
(check-set-mode! 'report-failed)

(check (sh-guard-overlay-rule-ids) => '())

(sh-guard-push-rule-ids! '("block.bash.rm"))
(check (sh-guard-overlay-rule-ids) => '("block.bash.rm"))

(sh-guard-push-rule-ids! '("block.write.inside-workspace"))
(check (sh-guard-overlay-rule-ids)
  =>
  '("block.write.inside-workspace" "block.bash.rm")
) ;check

(sh-guard-pop-rule-ids!)
(check (sh-guard-overlay-rule-ids) => '("block.bash.rm"))

(sh-guard-pop-rule-ids!)
(check (sh-guard-overlay-rule-ids) => '())

(check-report)
