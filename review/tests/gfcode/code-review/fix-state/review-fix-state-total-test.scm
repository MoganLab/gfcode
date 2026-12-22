;; review-fix-state-total
;; 返回批次中的任务总数。
;;
;; 语法
;; ----
;; (review-fix-state-total state)
;;
;; 参数
;; ----
;; state : review-fix-state?
;; Review Fix 批次状态。
;;
;; 返回值
;; ----
;; integer
;; 批次内条目数量，与修复状态无关。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define (f n)
  (make-pi-review-finding "HIGH" "a" #f "t" n #f)
) ;define
(check (review-fix-state-total (make-review-fix-state '())) => 0)
(check
  (review-fix-state-total
    (make-review-fix-state (list (cons 3 (f "a"))))
  ) ;review-fix-state-total
  =>
  1
) ;check
(check
  (review-fix-state-total
    (make-review-fix-state (list (cons 3 (f "a")) (cons 8 (f "b"))))
  ) ;review-fix-state-total
  =>
  2
) ;check

(check-report)
