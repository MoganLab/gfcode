;; review-fix-todo-render!
;; 通过扩展上下文发布紧凑 Widget、完整清单快照和状态栏。
;;
;; 语法
;; ----
;; (review-fix-todo-render! ctx state)
;;
;; 参数
;; ----
;; ctx : extension-context?，extra 中可含 ui 过程。state : review-fix-state?
;;
;; 返回值
;; ----
;; boolean，始终返回 #t；无 ui 时不发送事件，且不覆盖其他 Status。
(import (liii check)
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
  (list (cons 1
          (finding "CRITICAL" "a.scm" 10 "crash" "First long problem description")
        ) ;cons
    (cons 3 (finding "HIGH" "b.scm" 20 "bug" "Third problem description"))
  ) ;list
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

(define (last-of key title)
  (let loop
    ((xs (reverse events)))
    (cond ((null? xs) #f)
          ((and (eq? (caar xs) key) (equal? (cadr (car xs)) title)) (car xs))
          (else (loop (cdr xs)))
    ) ;cond
  ) ;let
) ;define

(let ((w (last-of 'widget "review-fix")))
  (check (cadddr w) => '(((placement . aboveEditor))))
  (check (pair? (caddr w)) => #t)
) ;let
(check (caddr (last-of 'widget "todos-snapshot"))
  =>
  (review-fix-todo-snapshot (make-review-fix-state selected))
) ;check
(check (caddr (last-of 'status "review-fix")) => "🔧 Fix 0/2")
(check (member "review-mode" (map cadr events)) => #f)

(check (review-fix-todo-render! (make-extension-context)
         (make-review-fix-state selected)
       ) ;review-fix-todo-render!
  =>
  #t
) ;check

(check-report)
