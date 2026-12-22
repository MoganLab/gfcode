;; review-fix-state-ref
;; 按原编号查询批次中的条目。
;;
;; 语法
;; ----
;; (review-fix-state-ref state id)
;;
;; 参数
;; ----
;; state : review-fix-state?
;; Review Fix 批次状态。
;;
;; id : integer
;; 要查找的原编号。
;;
;; 返回值
;; ----
;; review-fix-entry? 或 #f
;; 找到对应编号的条目，未找到返回 #f；id 非整数抛 type-error。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define st
  (make-review-fix-state (list (cons 1 (make-pi-review-finding "HIGH" "a" #f "t" "one" #f))
                           (cons 9 (make-pi-review-finding "LOW" "b" #f "t" "nine" #f))
                         ) ;list
  ) ;make-review-fix-state
) ;define

(check (review-fix-entry-id (review-fix-state-ref st 9)) => 9)
(check (review-fix-state-ref st 5) => #f)
(check (review-fix-state-ref st 0) => #f)
(check (review-fix-state-ref (make-review-fix-state '()) 1) => #f)
(check-catch 'type-error (review-fix-state-ref st "1"))

(check-report)
