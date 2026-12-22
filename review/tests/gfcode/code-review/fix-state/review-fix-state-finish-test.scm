;; review-fix-state-finish
;; 批次正常结束时结算所有未收到明确结果的项目。
;;
;; 语法
;; ----
;; (review-fix-state-finish state)
;;
;; 参数
;; ----
;; state : review-fix-state?
;; 当前批次状态（非该类型抛 type-error）。
;;
;; 返回值
;; ----
;; review-fix-state?
;; 将 pending 和 in-progress 项变为 unconfirmed 的新状态；
;; 已有 done、skipped、failed 保持不变。重复调用幂等，原状态不变。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
  (gfcode view todo-item)
) ;import
(check-set-mode! 'report-failed)

(define (f m)
  (make-pi-review-finding "HIGH" "a.scm" 1 "bug" m #f)
) ;define

(define s0
  (make-review-fix-state (list (cons 1 (f "1")) (cons 2 (f "2")) (cons 3 (f "3")) (cons 4 (f "4")))
  ) ;make-review-fix-state
) ;define

(define s1
  (review-fix-state-apply-text s0 "[FIX:1:FIXED] [FIX:2:SKIPPED] [FIX:3:START]")
) ;define

(define s2 (review-fix-state-finish s1))

(check
  (map (lambda (e) (todo-item-status (review-fix-entry-todo e)))
    (review-fix-state-items s2)
  ) ;map
  =>
  '(done skipped unconfirmed unconfirmed)
) ;check
(check (review-fix-state-fixed-count s2) => 1)

(check
  (eq? (review-fix-entry-todo (review-fix-state-ref s2 1))
    (review-fix-entry-todo (review-fix-state-ref (review-fix-state-finish s2) 1))
  ) ;eq?
  =>
  #t
) ;check
(check
  (map (lambda (e) (todo-item-status (review-fix-entry-todo e)))
    (review-fix-state-items (review-fix-state-finish (review-fix-state-finish s2)))
  ) ;map
  =>
  '(done skipped unconfirmed unconfirmed)
) ;check

(check
  (map (lambda (e) (todo-item-status (review-fix-entry-todo e)))
    (review-fix-state-items s1)
  ) ;map
  =>
  '(done skipped in-progress pending)
) ;check

(check-catch 'type-error (review-fix-state-finish '()))

(check-report)
