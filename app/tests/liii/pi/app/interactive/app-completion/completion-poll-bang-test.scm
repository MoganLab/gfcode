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
  (liii pi app interactive app)
  (liii pi app interactive state)
  (liii pi app interactive app-completion)
  (liii pi app interactive completion-jobs)
) ;import
(check-set-mode! 'report-failed)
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
