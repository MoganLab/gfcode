;; review-fix-todo-clear!
;; 清除 Fix 可见 Widget、完整清单快照和独立状态栏。
;;
;; 语法
;; ----
;; (review-fix-todo-clear! ctx)
;;
;; 参数
;; ----
;; ctx : extension-context?，extra 中可含 ui 过程。
;;
;; 返回值
;; ----
;; boolean，始终返回 #t，可重复调用。
(import (liii check)
  (liii list)
  (liii pi code core extensions)
  (gfcode code-review fix-state)
  (gfcode code-review fix-todo-view)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define (finding sev file line cat msg)
  (make-pi-review-finding sev file line cat msg #f)
) ;define

(define selected
  (list (cons 1 (finding "CRITICAL" "a.scm" 10 "crash" "First")))
) ;define

(define events '())

(define ui
  (lambda (key title value . opts)
    (set! events (append events (list (list key title value opts))))
    #t
  ) ;lambda
) ;define

(define ctx (make-extension-context :extra (list (cons 'ui ui))))

(check (review-fix-todo-render! ctx (make-review-fix-state selected)) => #t)
(check (review-fix-todo-clear! ctx) => #t)
(check (review-fix-todo-clear! ctx) => #t)
(let ((clears (filter (lambda (e) (eq? (caddr e) #f)) events)))
  (check (length clears) => 6)
) ;let

(check (review-fix-todo-clear! (make-extension-context)) => #t)

(check-report)
