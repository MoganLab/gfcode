;; review-fix-progress-action
;; 读取进度标记对应的规范化动作符号。
;;
;; 语法
;; ----
;; (review-fix-progress-action progress)
;;
;; 参数
;; ----
;; progress : review-fix-progress?
;; 解析得到的 Fix 进度记录。
;;
;; 返回值
;; ----
;; symbol
;; start、fixed、skipped 或 failed 之一。

(import (scheme base) (liii check) (gfcode code-review fix-state))
(check-set-mode! 'report-failed)

(define ps
  (review-fix-parse-progress "[FIX:1:START] [FIX:1:FIXED] [FIX:1:SKIPPED] [FIX:1:FAILED]"
  ) ;review-fix-parse-progress
) ;define
(check (map review-fix-progress-action ps) => '(start fixed skipped failed))

(check-report)
