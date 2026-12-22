;; review-fix-state-abort
;; 用户中止或异常退出时结算所有未收到明确结果的项目。
;;
;; 语法
;; ----
;; (review-fix-state-abort state)
;;
;; 参数
;; ----
;; state : review-fix-state?
;; 当前批次状态（非该类型抛 type-error）。
;;
;; 返回值
;; ----
;; review-fix-state?
;; 将 pending 和 in-progress 项变为 unconfirmed 的新状态，
;; 保留已明确上报的 done、skipped、failed；重复调用幂等。
;; 不会把未确认项目伪报为 done，也不执行任何清理或 UI 操作。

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
  (make-review-fix-state (list (cons 5 (f "5")) (cons 6 (f "6")) (cons 7 (f "7")))
  ) ;make-review-fix-state
) ;define

(define s1 (review-fix-state-apply-text s0 "[FIX:5:FAILED] [FIX:6:START]"))

(define s2 (review-fix-state-abort s1))

(check
  (map (lambda (e) (todo-item-status (review-fix-entry-todo e)))
    (review-fix-state-items s2)
  ) ;map
  =>
  '(failed unconfirmed unconfirmed)
) ;check
(check (review-fix-state-fixed-count s2) => 0)

(check
  (map (lambda (e) (todo-item-status (review-fix-entry-todo e)))
    (review-fix-state-items (review-fix-state-abort s2))
  ) ;map
  =>
  '(failed unconfirmed unconfirmed)
) ;check

(check-catch 'type-error (review-fix-state-abort #f))

(check-report)
