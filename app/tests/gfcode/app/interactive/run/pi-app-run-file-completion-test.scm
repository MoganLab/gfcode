;; pi-app-run
;; 使用真实主循环分发按键：第一次回车接受路径，第二次才提交。
;; 语法
;; ----
;; (pi-app-run app)
;; 参数
;; ----
;; app 使用虚拟终端、可控时钟和 mock 消息处理器。
;; 返回值
;; ----
;; 退出时返回真；文件菜单不提交消息，待查请求不拦截原文提交。
(import (scheme base)
  (liii check)
  (liii tui)
  (liii go)
  (liii pi agent queue)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive run)
  (gfcode app interactive completion-jobs)
) ;import
(check-set-mode! 'report-failed)

(define (scenario keys result expected)
  (let* ((vt (make-virtual-terminal))
         (submitted '())
         (time 0)
         (jobs
           (make-completion-jobs (lambda () (set! time (+ time 21)) time)
             (lambda (id req) (lambda (op) (and (eq? op 'poll) result)))
           ) ;make-completion-jobs
         ) ;jobs
         (app
           (make-pi-app
             :terminal        vt
             :completion-jobs jobs
             :handler         (lambda (a m) (set! submitted (cons m submitted)))
           ) ;make-pi-app
         ) ;app
        ) ;
    (for-each (lambda (k) (virtual-terminal-push-key! vt k)) keys)
    (check (pi-app-run app) => #t)
    (check submitted => (list expected))
    (check (editor-history-list (pi-app-editor app)) => (list expected))
  ) ;let*
) ;define
(scenario '("@edi" page-down enter enter ctrl-d)
  '(items ((value . "editor.scm") (directory? . #f) (label . "editor.scm")))
  "@editor.scm "
) ;scenario
(scenario '("@slow" enter ctrl-d) #f "@slow")
(scenario '("@slow" escape "x" enter ctrl-d) #f "@slowx")

;; Ctrl+V 的读取回调作为两次按键之间的观察点，不改写输入。
(let* ((vt (make-virtual-terminal))
       (edits '())
       (now 0)
       (jobs
         (make-completion-jobs (lambda () (set! now (+ now 25)) now)
           (lambda (id req)
             (lambda (op)
               (and (eq? op 'poll)
                 '(items ((value . "file") (directory? . #f) (label . "file")))
               ) ;and
             ) ;lambda
           ) ;lambda
         ) ;make-completion-jobs
       ) ;jobs
       (app (make-pi-app
              :terminal        vt
              :completion-jobs jobs
              :handler         (lambda _ (error "unexpected submit"))
            ) ;make-pi-app
       ) ;app
       (queue (pi-app-queue app))
       (ed (pi-app-editor app))
      ) ;
  (pi-queue-set-busy! queue)
  (for-each (lambda (k) (virtual-terminal-push-key! vt k))
    '("@f" enter ctrl-v ctrl-c "@f" escape ctrl-v ctrl-c ctrl-d)
  ) ;for-each
  (define (inspect)
    (set! edits (cons (editor-text ed) edits))
    (check (editor-history-list ed) => '())
    (check (pi-queue-length queue) => 0)
    (check (%pi-app-steering-pending app) => '())
    ;; Enter 只接受补全；busy 时 Esc 同时关闭补全并中止当前轮。
    (check (chan-try-recv! (pi-app-abort-chan app) #f)
      =>
      (if (= 2 (length edits)) 'abort #f)
    ) ;check
    (when (= 2 (length edits))
      (pi-queue-finish-task! queue)
    ) ;when
    #f
  ) ;define
  (pi-app-run app "" '() (lambda () #f) inspect (lambda () #f))
  (check edits => '("@f" "@file "))
) ;let*

(check-report)
