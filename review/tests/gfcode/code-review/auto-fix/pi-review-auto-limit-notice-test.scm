;; pi-review-auto-limit-notice
;; 生成达到自动修复上限的说明文本。
;;
;; 语法
;; ----
;; (pi-review-auto-limit-notice count)
;;
;; 参数
;; ----
;; count : integer?
;; 已执行的修复轮数。
;;
;; 返回值
;; ----
;; string?
;; 包含上限次数和剩余问题不再自动修复说明的文本。

(import (liii check) (liii string) (gfcode code-review auto-fix))

(check-set-mode! 'report-failed)
(let ((s (pi-review-auto-limit-notice 5)))
  (check-true (string? s))
  (check-true (string-contains? s "5"))
  (check-true (string-contains? s "CRITICAL/HIGH"))
) ;let

(check-report)
