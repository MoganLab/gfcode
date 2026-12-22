;; pi-app-try-todos!
;; 判断并接管无参数 /todos；无快照、带参数或其他命令时返回 #f 供调用方回退。
;;
;; 语法
;; ----
;; (pi-app-try-todos! app command args)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;; command : string? or extension-command-def?
;; 命令名或扩展命令记录（兼容 "todos" 与 "/todos"）。
;; args : string?
;; 已去除首尾空白的参数文本。
;;
;; 返回值
;; ----
;; 接管并打开完整清单时返回 #t，否则返回 #f。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan" "../guard")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii pi agent queue)
  (liii pi code core extensions)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive state)
  (gfcode app interactive app-todos)
) ;import
(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 90 :height 28))
) ;define

(define (todos-cmd)
  (make-extension-command-def "todos" "Show todos" (lambda args #t))
) ;define

;; 空闲、队列忙碌时都能接管；命令名兼容 todos 与 /todos
(let* ((app (make-app)) (q (pi-app-queue app)))
  (handle-extension-ui! app
    'widget
    %todos-snapshot-widget-title
    '(((id . 7) (title . "高优先级") (status . pending)))
  ) ;handle-extension-ui!
  ;; 快照 Widget 不进入可见 Widget 集合
  (check (extension-ui-state-ref (%pi-app-extension-ui app) 'widget "todos-snapshot")
    =>
    #f
  ) ;check
  (check (pi-app-try-todos! app (todos-cmd) "") => #t)
  (check-true (pi-app-todos-active? app))
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-todos-active? app))
  (pi-queue-set-busy! q)
  (check (pi-app-try-todos! app "/todos" "") => #t)
  (check-true (pi-app-todos-active? app))
  (pi-app-handle-input! app 'enter)
  (check (pi-app-try-todos! app (todos-cmd) "all") => #f)
  (check (pi-app-try-todos! app
           (make-extension-command-def "plan" "p" (lambda args #t))
           ""
         ) ;pi-app-try-todos!
    =>
    #f
  ) ;check
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
) ;let*

;; 快照清除或 #f 时返回 #f，交由 Plan 原扩展命令路径处理
(let* ((registry (make-extension-registry))
       (dispatched (vector #f))
       (app (make-app))
       (q (pi-app-queue app))
      ) ;
  (set-default-extension-registry! registry)
  (register-command! (default-extension-registry)
    (make-extension-command-def "todos"
      "Show plan steps"
      (lambda args (vector-set! dispatched 0 'called) #t)
    ) ;make-extension-command-def
  ) ;register-command!
  (register-command! (default-extension-registry)
    (make-extension-command-def "/todos"
      "Show plan steps"
      (lambda args (vector-set! dispatched 0 'called) #t)
    ) ;make-extension-command-def
  ) ;register-command!
  (pi-app-submit! app "/todos")
  ;; 无快照且空闲：进入 worker jobs-chan（extension_command 派发）
  (check (car (chan-try-recv! (pi-app-jobs-chan app) #f)) => 'extension_command)
  ;; 安装快照后即使 queue busy 也由前台直接接管，不投递 worker
  (pi-queue-set-busy! q)
  (pi-app-sync-todos-snapshot! app '(((id . 1) (title . "A") (status . pending))))
  (pi-app-submit! app "/todos")
  (check-true (pi-app-todos-active? app))
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  ;; 快照清除后无参数 /todos 再回退
  (pi-app-handle-input! app 'escape)
  (pi-app-clear-todos-snapshot! app)
  (check-false (pi-app-todos-active? app))
  (pi-queue-set-busy! q)
  (check (pi-app-try-todos! app "todos" "") => #f)
  (pi-app-submit! app "/todos")
  ;; busy 下常规 /todos 命令回退会提示等待，但前台并未误打开 Todo 预览
  (check-false (pi-app-todos-active? app))
  (set-default-extension-registry! #f)
) ;let*

(check-report)
