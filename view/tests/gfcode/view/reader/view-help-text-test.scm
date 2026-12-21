;; view-help-text
;; gf view / /view 共用的帮助说明字符串常量。
;;
;; 语法
;; ----
;; view-help-text
;;
;; 参数
;; ----
;; 无参数（字符串常量）。
;;
;; 返回值
;; ----
;; string? 多行帮助说明。

(import (scheme base) (liii check) (liii string) (gfcode view reader))
(check-set-mode! 'report-failed)

(check-true (string? view-help-text))
(check-true (string-contains? view-help-text "Syntax highlighting"))
(check-true (string-contains? view-help-text "--ref <ref>"))
(check-true (string-contains? view-help-text "No diff."))
(check-true (string-contains? view-help-text "Space or PageDown (PgDn): page down")
) ;check-true
(check-true (string-contains? view-help-text "PageUp (PgUp): page up"))

(check-report)
