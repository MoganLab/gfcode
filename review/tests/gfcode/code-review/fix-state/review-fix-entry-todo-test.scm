;; review-fix-entry-todo
;; 读取条目当前对应的公共展示待办记录。
;;
;; 语法
;; ----
;; (review-fix-entry-todo entry)
;;
;; 参数
;; ----
;; entry : review-fix-entry?
;; Review Fix 批次条目。
;;
;; 返回值
;; ----
;; todo-item?
;; 不可变的公共展示记录，包含编号、标题、状态、严重程度、位置和完整描述。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
  (gfcode view todo-item)
) ;import
(check-set-mode! 'report-failed)

(define f
  (make-pi-review-finding "HIGH" "worker.scm" 246 "crash" "处理异常退出" #f)
) ;define

(define st (make-review-fix-state (list (cons 3 f))))
(check-true (todo-item? (review-fix-entry-todo (review-fix-state-ref st 3))))
(check (todo-item-title (review-fix-entry-todo (review-fix-state-ref st 3)))
  =>
  "crash"
) ;check

(check-report)
