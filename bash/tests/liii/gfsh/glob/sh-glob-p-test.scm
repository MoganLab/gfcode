;; sh-glob?
;; 判定节点是否为 sh-glob 活动模式节点。
;;
;; 语法
;; ----
;; (sh-glob? node) -> boolean?
;;
;; 参数
;; ----
;; node : any?
;; 待判定的 AST 节点或值。
;;
;; 返回值
;; ------
;; 仅当 node 为 (sh-glob <string>) 形式时返回 #t。

(import (scheme base) (liii check) (liii gfsh glob))
(check-set-mode! 'report-failed)

(check-true (sh-glob? '(sh-glob "*.log")))
(check-true (sh-glob? (sh-glob "a?.txt")))
(check-false (sh-glob? "*.log"))
(check-false (sh-glob? '(sh-path "*.log")))
(check-false (sh-glob? '(sh-concat "*" "x")))
(check-false (sh-glob? '(sh-glob)))
(check-false (sh-glob? '(sh-glob 123)))

(check-report)
