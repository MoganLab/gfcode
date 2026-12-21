;; markdown-filename?
;; Markdown 文件名识别：与 highlight markdown 语法定义的扩展名一致，大小写不敏感。
;;
;; 语法
;; ----
;; (markdown-filename? filename)
;;
;; 参数
;; ----
;; filename : string
;; 文件名或路径。
;;
;; 返回值
;; ----
;; boolean
;; 扩展名为 .md、.markdown、.mmd（任意大小写）时为 #t，否则为 #f。

(import (scheme base) (liii check) (gfcode view file))
(check-set-mode! 'report-failed)

(check-true (markdown-filename? "notes.md"))
(check-true (markdown-filename? "NOTES.MD"))
(check-true (markdown-filename? "dir/notes.md"))
(check-true (markdown-filename? "readme.markdown"))
(check-true (markdown-filename? "readme.MARKDOWN"))
(check-true (markdown-filename? "chart.mmd"))
(check-true (markdown-filename? "chart.MMD"))
(check-false (markdown-filename? "notes.txt"))
(check-false (markdown-filename? "notes.mdx"))
(check-false (markdown-filename? "md"))

(check-report)
