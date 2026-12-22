;; review-fix-entry?
;; 判断值是否为 Review Fix 批次条目记录。
;;
;; 语法
;; ----
;; (review-fix-entry? value)
;;
;; 参数
;; ----
;; value : any
;; 待判断的值。
;;
;; 返回值
;; ----
;; boolean
;; 是批次条目记录返回 #t，否则返回 #f。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define st
  (make-review-fix-state (list (cons 1 (make-pi-review-finding "HIGH" "a" 1 "t" "m" #f)))
  ) ;make-review-fix-state
) ;define
(check (review-fix-entry? (car (review-fix-state-items st))) => #t)
(check (review-fix-entry? (review-fix-state-ref st 1)) => #t)
(check (review-fix-entry? st) => #f)
(check (review-fix-entry? (review-fix-entry-todo (review-fix-state-ref st 1)))
  =>
  #f
) ;check
(check (review-fix-entry? '()) => #f)

(check-report)
