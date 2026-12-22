;; PI_REVIEW_MAX_AUTO_FIXES
;; 自动修复轮次上限常量。
;;
;; 语法
;; ----
;; PI_REVIEW_MAX_AUTO_FIXES
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; integer?
;; 固定为 5，对应最多 5 次 fix 和第 6 次最终 review。

(import (liii check) (gfcode code-review auto-fix))

(check-set-mode! 'report-failed)
(check PI_REVIEW_MAX_AUTO_FIXES => 5)

(check-report)
