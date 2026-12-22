;; review-fix-state-items
;; 按创建顺序返回批次的全部条目。
;;
;; 语法
;; ----
;; (review-fix-state-items state)
;;
;; 参数
;; ----
;; state : review-fix-state?
;; Review Fix 批次状态。
;;
;; 返回值
;; ----
;; list
;; 由 review-fix-entry? 组成的列表，顺序与创建时一致，不重新排序或重编号。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
  (gfcode view todo-item)
) ;import
(check-set-mode! 'report-failed)

(define f (lambda (m) (make-pi-review-finding "HIGH" "a.scm" #f "bug" m #f)))

(define st
  (make-review-fix-state (list (cons 7 (f "seven")) (cons 2 (f "two"))))
) ;define

(define items (review-fix-state-items st))
(check (map review-fix-entry-id items) => '(7 2))
(check
  (map (lambda (e) (todo-item-title (review-fix-entry-todo e))) items)
  =>
  '("bug" "bug")
) ;check

(check (review-fix-state-items (make-review-fix-state '())) => '())

(check-report)
