;; sh-path-value
;; 取 sh-path 节点内的路径字符串。
;;
;; 语法
;; ----
;; (sh-path-value node) -> string?
;;
;; 参数
;; ----
;; node : (sh-path path) 节点。
;;
;; 返回值
;; ------
;; 节点内的路径字符串。

(import (scheme base)
  (liii check)
  (liii gfsh path)
) ;import
(check-set-mode! 'report-failed)

(check (sh-path-value (sh-path "/tmp/a.txt")) => "/tmp/a.txt")
(check (sh-path-value (sh-path "/d/project")) => "/d/project")
(check (sh-path-value '(sh-path "C:/Users/x")) => "C:/Users/x")

(check-report)
