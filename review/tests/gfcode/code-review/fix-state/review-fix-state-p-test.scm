;; review-fix-state?
;; 判断值是否为 Review Fix 批次状态记录。
;;
;; 语法
;; ----
;; (review-fix-state? value)
;;
;; 参数
;; ----
;; value : any
;; 待判断的值。
;;
;; 返回值
;; ----
;; boolean
;; 是 make-review-fix-state 创建的记录返回 #t，否则返回 #f。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(check (review-fix-state? (make-review-fix-state '())) => #t)
(check
  (review-fix-state?
    (make-review-fix-state (list (cons 1 (make-pi-review-finding "LOW" "a" 1 "t" "m" #f)))
    ) ;make-review-fix-state
  ) ;review-fix-state?
  =>
  #t
) ;check
(check (review-fix-state? '()) => #f)
(check (review-fix-state? #f) => #f)
(check (review-fix-state? '((1 . x))) => #f)

(check-report)
