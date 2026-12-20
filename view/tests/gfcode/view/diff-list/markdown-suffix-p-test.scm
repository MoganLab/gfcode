;; markdown-suffix?
;; 判断路径是否以 .md 或 .markdown 后缀结尾（大小写不敏感）。
;;
;; 语法
;; ----
;; (markdown-suffix? path)
;;
;; 参数
;; ----
;; path：文件路径字符串。
;;
;; 返回值
;; ----
;; 布尔值，后缀匹配返回 #t，否则 #f。

(import (scheme base) (liii check) (gfcode view diff-list))
(check-set-mode! 'report-failed)

(check (markdown-suffix? "README.md") => #t)
(check (markdown-suffix? "a/b.MD") => #t)
(check (markdown-suffix? "notes.markdown") => #t)
(check (markdown-suffix? "Notes.MARKDOWN") => #t)
(check (markdown-suffix? "code.scm") => #f)
(check (markdown-suffix? "noext") => #f)
(check (markdown-suffix? "readme.md.txt") => #f)

(check-report)
