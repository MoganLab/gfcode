;; view-usage-text
;; gf view / /view 共用的用法字符串常量。
;;
;; 语法
;; ----
;; view-usage-text
;;
;; 参数
;; ----
;; 无参数（字符串常量）。
;;
;; 返回值
;; ----
;; string? 包含两种用法的多行字符串。

(import (scheme base) (liii check) (liii string) (gfcode view reader))
(check-set-mode! 'report-failed)

(check-true (string? view-usage-text))
(check-true (string-contains? view-usage-text "Usage: gf view <file>"))
(check-true (string-contains? view-usage-text "gf view --ref <ref>"))

(check-report)
