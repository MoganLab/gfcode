;; PI_REVIEW_DIFF_MAX_CHARS
;; Diff Review 内嵌提示词的内容预算（字符数）。
;;
;; 语法
;; ----
;; PI_REVIEW_DIFF_MAX_CHARS
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; integer?
;; 字符数上限，数值为 24000。

(import (liii check) (gfcode code-review diff))

(check-set-mode! 'report-failed)

(check PI_REVIEW_DIFF_MAX_CHARS => 24000)

(check-report)
