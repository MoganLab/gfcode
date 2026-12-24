;; sh-path
;; 描述明显路径形态的 Bash AST 节点，只表达“该 word 具有路径形态”，
;; 不决定用途、权限或平台转换。默认展开保留原始路径字符串。
;;
;; 语法
;; ----
;; (sh-path path) -> (sh-path path)
;; (sh-path? node) -> boolean?
;; (sh-path-value node) -> string?
;; (sh-path-like-string? s) -> boolean?
;;
;; 参数
;; ----
;; path : string?
;; path-string 形态的路径字符串。
;;
;; 返回值
;; ------
;; sh-path 构造 (sh-path path) 节点；sh-path? 判定节点；sh-path-value
;; 取节点内路径字符串；sh-path-like-string? 判断字符串是否具有明显路径形态。

(import (scheme base)
  (liii check)
  (liii gfsh path)
) ;import
(check-set-mode! 'report-failed)

;; 构造与取值。
(check (sh-path "/tmp/a.txt") => (sh-path "/tmp/a.txt"))
(check (sh-path-value (sh-path "/d/project")) => "/d/project")

;; sh-path? 只认 sh-path 节点。
(check-true (sh-path? '(sh-path "/tmp/a.txt")))
(check-false (sh-path? "/tmp/a.txt"))
(check-false (sh-path? '("sh-path" "/tmp/a.txt")))
(check-false (sh-path? '(sh-ref "TMP")))
(check-false (sh-path? '(sh-concat "a" "b")))
(check-false (sh-path? '()))
(check-false (sh-path? '(sh-path)))
(check-false (sh-path? '(sh-path 123)))

;; sh-path-like-string?：明显路径形态。
(check-true (sh-path-like-string? "/tmp/a.txt"))
(check-true (sh-path-like-string? "/tmp"))
(check-true (sh-path-like-string? "/c/Users/darcy"))
(check-true (sh-path-like-string? "/d/project"))
(check-true (sh-path-like-string? "/usr/bin"))
(check-true (sh-path-like-string? "/a"))
(check-true (sh-path-like-string? "C:/Users/darcy"))
(check-true (sh-path-like-string? "C:\\Users\\darcy"))
(check-true (sh-path-like-string? "./test.scm"))
(check-true (sh-path-like-string? "../README.md"))

;; 非明显路径：普通文件名、URL、选项、多段相对路径。
(check-false (sh-path-like-string? "README.md"))
(check-false (sh-path-like-string? "test.scm"))
(check-false (sh-path-like-string? "foo/bar"))
(check-false (sh-path-like-string? "https://example.com/a"))
(check-false (sh-path-like-string? "--dry-run"))
(check-false (sh-path-like-string? "-r"))
(check-false (sh-path-like-string? ""))
(check-false (sh-path-like-string? 123))

;; /dev/null 保留为普通字符串（由重定向层单独识别，不强制为路径）。
(check-true (sh-path-like-string? "/dev/null"))

(check-report)
