;; review-fix-progress-id
;; 读取进度标记中的原编号。
;;
;; 语法
;; ----
;; (review-fix-progress-id progress)
;;
;; 参数
;; ----
;; progress : review-fix-progress?
;; 解析得到的 Fix 进度记录。
;;
;; 返回值
;; ----
;; integer
;; 标记中的正整数原编号。

(import (scheme base) (liii check) (gfcode code-review fix-state))
(check-set-mode! 'report-failed)

(define ps (review-fix-parse-progress "[FIX:15:FIXED] [FIX:2:START]"))
(check (review-fix-progress-id (car ps)) => 15)
(check (review-fix-progress-id (cadr ps)) => 2)

(check-report)
