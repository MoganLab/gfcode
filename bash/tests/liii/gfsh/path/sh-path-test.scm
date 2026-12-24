;; sh-path
;; 构造 sh-path AST 节点，表达明显路径形态的 Shell word。
;;
;; 语法
;; ----
;; (sh-path path) -> (sh-path path)
;;
;; 参数
;; ----
;; path : string?
;; 路径字符串。
;;
;; 返回值
;; ------
;; (sh-path path) 节点。

(import (scheme base) (liii check) (liii gfsh path))
(check-set-mode! 'report-failed)

(check (sh-path "/tmp/a.txt") => (sh-path "/tmp/a.txt"))
(check (sh-path "/d/project") => (sh-path "/d/project"))
(check (sh-path "C:/Users/x") => (sh-path "C:/Users/x"))

(check-report)
