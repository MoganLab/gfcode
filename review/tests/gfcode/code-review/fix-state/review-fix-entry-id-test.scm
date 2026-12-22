;; review-fix-entry-id
;; 读取条目保存的原编号。
;;
;; 语法
;; ----
;; (review-fix-entry-id entry)
;;
;; 参数
;; ----
;; entry : review-fix-entry?
;; Review Fix 批次条目。
;;
;; 返回值
;; ----
;; integer
;; 创建批次时给定的原编号，不随顺序变化。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define f (make-pi-review-finding "HIGH" "a" 1 "t" "m" #f))

(define st (make-review-fix-state (list (cons 12 f) (cons 3 f))))
(check (review-fix-entry-id (review-fix-state-ref st 12)) => 12)
(check (map review-fix-entry-id (review-fix-state-items st)) => '(12 3))

(check-report)
