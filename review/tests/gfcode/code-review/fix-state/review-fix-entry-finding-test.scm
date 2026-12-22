;; review-fix-entry-finding
;; 读取条目对应的原始审查问题记录。
;;
;; 语法
;; ----
;; (review-fix-entry-finding entry)
;;
;; 参数
;; ----
;; entry : review-fix-entry?
;; Review Fix 批次条目。
;;
;; 返回值
;; ----
;; pi-review-finding?
;; 创建批次时传入的原始 finding，状态迁移过程中保持不变。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define f
  (make-pi-review-finding "CRITICAL" "a.scm" 10 "sec" "原始描述" "建议")
) ;define

(define st (make-review-fix-state (list (cons 5 f))))
(check (eq? (review-fix-entry-finding (review-fix-state-ref st 5)) f) => #t)

(define st2 (review-fix-state-apply-text st "[FIX:5:FIXED]"))
(check (eq? (review-fix-entry-finding (review-fix-state-ref st2 5)) f) => #t)

(check-report)
