;; completion-poll!
;; 只显示当前快照的搜索结果，缺少 fd 每个会话只提示一次。
;; 语法
;; ----
;; (completion-poll! app)
;; 参数
;; ----
;; app 为带有可控后台执行器的虚拟终端应用。
;; 返回值
;; ----
;; 界面发生变化时返回真，否则返回假。
(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive render)
  (gfcode app interactive app-completion)
  (gfcode app interactive completion-jobs)
) ;import
(check-set-mode! 'report-failed)
(let* ((now 0)
       (ready '(items ((value . "one") (label . "one"))))
       (jobs
         (make-completion-jobs (lambda () now)
           (lambda (id req) (lambda (op) (and (eq? op 'poll) ready)))
         ) ;make-completion-jobs
       ) ;jobs
       (app (make-pi-app :terminal (make-virtual-terminal) :completion-jobs jobs))
      ) ;
  (define (input-row)
    (call-with-values (lambda () (pi-app-frame-lines app))
      (lambda (lines cursor) (cdr cursor))
    ) ;call-with-values
  ) ;define
  (pi-app-handle-input! app "@a")
  (set! now 20)
  (check-true (completion-poll! app))
  (let ((menu (pi-app-completion-menu app)) (row (input-row)))
    (check (select-list-items menu) => '(((value . "one") (label . "one"))))
    (set! ready '(items ((value . "two") (label . "two"))))
    (pi-app-handle-input! app "b")
    (check (pi-app-completion-menu app) => menu)
    (pi-app-handle-input! app 'enter)
    (check (editor-text (pi-app-editor app)) => "@ab")
    (set! now 40)
    (check-true (completion-poll! app))
    (set! menu (pi-app-completion-menu app))
    (check (select-list-items menu) => '(((value . "two") (label . "two"))))
    (set! ready
      '(items ((value . "three") (label . "three"))
         ((value . "four") (label . "four")))
    ) ;set!
    (pi-app-handle-input! app 'backspace)
    (check (pi-app-completion-menu app) => menu)
    (set! now 60)
    (check-true (completion-poll! app))
    (check (select-list-items (pi-app-completion-menu app)) => (cdr ready))
    (check (input-row) => row)
    (set! ready '(items))
    (pi-app-handle-input! app "z")
    (check (input-row) => row)
    (set! now 80)
    (completion-poll! app)
    (check (pi-app-completion-menu app) => #f)
  ) ;let
) ;let*

(let* ((now 0)
       (ready '(unavailable))
       (jobs
         (make-completion-jobs (lambda () now)
           (lambda (id req) (lambda (op) (and (eq? op 'poll) ready)))
         ) ;make-completion-jobs
       ) ;jobs
       (app (make-pi-app :terminal (make-virtual-terminal) :completion-jobs jobs))
       (ed (pi-app-editor app))
      ) ;
  (pi-app-handle-input! app "@a")
  (set! now 20)
  (check (completion-poll! app) => #t)
  (check-true (string? (pi-app-flash-message app)))
  (pi-app-flash-clear! app)
  (pi-app-handle-input! app "b")
  (set! now 40)
  (completion-poll! app)
  (check (pi-app-flash-message app) => #f)
  (pi-app-handle-input! app "c")
  (editor-set-cursor! ed 0 0)
  (check (completion-poll! app) => #t)
  (check (%pi-app-completion app) => #f)
  (check (editor-text ed) => "@abc")
) ;let*

(check-report)
