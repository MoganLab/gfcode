;; sh-path?
;; 判定节点是否为 sh-path 节点。
;;
;; 语法
;; ----
;; (sh-path? node) -> boolean?
;;
;; 参数
;; ----
;; node : any?
;; 待判定的 AST 节点或值。
;;
;; 返回值
;; ------
;; 仅当 node 为 (sh-path <string>) 形式时返回 #t。

(import (scheme base)
  (liii check)
  (liii gfsh path)
) ;import
(check-set-mode! 'report-failed)

(check-true (sh-path? '(sh-path "/tmp/a.txt")))
(check-true (sh-path? (sh-path "/d/project")))
(check-false (sh-path? "/tmp/a.txt"))
(check-false (sh-path? '("sh-path" "/tmp/a.txt")))
(check-false (sh-path? '(sh-ref "TMP")))
(check-false (sh-path? '(sh-concat "a" "b")))
(check-false (sh-path? '()))
(check-false (sh-path? '(sh-path)))
(check-false (sh-path? '(sh-path 123)))

(check-report)
