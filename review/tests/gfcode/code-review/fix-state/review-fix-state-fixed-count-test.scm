;; review-fix-state-fixed-count
;; 统计明确标记为已修复的任务数量。
;;
;; 语法
;; ----
;; (review-fix-state-fixed-count state)
;;
;; 参数
;; ----
;; state : review-fix-state?
;; Review Fix 批次状态。
;;
;; 返回值
;; ----
;; integer
;; 仅统计状态为 done（FIXED）的条目；skipped、failed、unconfirmed
;; 与 pending 均不计入。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define (f m)
  (make-pi-review-finding "HIGH" "a" #f "t" m #f)
) ;define

(define st
  (make-review-fix-state (list (cons 1 (f "a")) (cons 2 (f "b")) (cons 3 (f "c")) (cons 4 (f "d")))
  ) ;make-review-fix-state
) ;define
(check (review-fix-state-fixed-count st) => 0)

(define st2
  (review-fix-state-apply-text st "[FIX:1:FIXED] [FIX:2:SKIPPED] [FIX:3:FAILED]")
) ;define
(check (review-fix-state-fixed-count st2) => 1)

(define st3 (review-fix-state-finish st2))
(check (review-fix-state-fixed-count st3) => 1)

(check-report)
