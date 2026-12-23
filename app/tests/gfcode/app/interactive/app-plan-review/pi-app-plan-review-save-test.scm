;; pi-app-plan-review save
;; 执行态 /plan 回看菜单第三项 Save plan.md as: 安装另存组件；保存成功或取消
;; 均返回对话，不中止后台执行，不触发暂停意图。
;;
;; 语法
;; ----
;; (pi-app-open-plan-review! app lines on-choice)
;;
;; 参数
;; ----
;; app : pi-app? lines : list? on-choice : procedure?
;;
;; 返回值
;; ----
;; 选择 Save 后挂载另存组件；组件完成（保存或取消）返回对话，
;; 队列仍忙碌，无暂停意图；写入的文件内容为回看快照全文。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii string)
  (liii path)
  (only (liii path)
    path
    path->string
    path-join
    path-temp-dir
    path-exists?
    path-read-text
    path-mkdir
    path-rmdir
    path-unlink
    path-dir?
  ) ;only
  (liii tui)
  (liii pi agent queue)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-plan-review)
) ;import
(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32))
) ;define

(define sample-lines '("# 计划" "" "Plan:" "1. 步骤"))

(define sample-markdown "# 计划\n\nPlan:\n1. 步骤")

;; 选择 Save：进入另存组件，输入路径保存后返回对话，不中止任务
(let* ((out-dir (path->string (path-join (path-temp-dir) "gf-plan-review-save")))
       (target (path->string (path-join out-dir "out.md")))
       (app (make-app))
       (q (pi-app-queue app))
       (choice-cell (vector #f))
      ) ;
  (path-mkdir (path out-dir) :parents #t :exist-ok #t)
  (pi-queue-set-busy! q)
  (pi-app-open-plan-review! app
    sample-lines
    (lambda (choice) (vector-set! choice-cell 0 choice))
  ) ;pi-app-open-plan-review!
  ;; 预览 Enter 进入菜单，下移两次到 Save，Enter
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'down)
  (pi-app-handle-input! app 'down)
  (pi-app-handle-input! app 'enter)
  (check-true (pi-app-plan-review-active? app))
  (let ((screen (string-join (component-render (pi-app-active-selector app) 90) "\n")))
    (check-true (string-contains? screen "Enter a .md file path:"))
  ) ;let
  ;; 输入路径并保存
  (for-each (lambda (c) (pi-app-handle-input! app c)) (string->list target))
  (pi-app-handle-input! app 'enter)
  ;; 保存后返回对话，队列仍忙碌，无暂停意图，未派发暂停
  (check-false (pi-app-plan-review-active? app))
  (check-true (pi-queue-busy? q))
  (check-false (%pi-app-plan-pause-pending? app))
  (check (vector-ref choice-cell 0) => #f)
  (check (path-read-text (path target)) => sample-markdown)
  (path-unlink target #t)
  (when (path-dir? (path out-dir))
    (path-rmdir out-dir)
  ) ;when
) ;let*

;; 选择 Save 后取消（Esc）：返回对话，不中止任务，不写文件
(let* ((out-dir (path->string (path-join (path-temp-dir) "gf-plan-review-save-cancel"))
       ) ;out-dir
       (app (make-app))
       (q (pi-app-queue app))
      ) ;
  (path-mkdir (path out-dir) :parents #t :exist-ok #t)
  (pi-queue-set-busy! q)
  (pi-app-open-plan-review! app sample-lines (lambda (choice) #t))
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'down)
  (pi-app-handle-input! app 'down)
  (pi-app-handle-input! app 'enter)
  ;; 另存组件中按 Esc 取消
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-plan-review-active? app))
  (check-true (pi-queue-busy? q))
  (check-false (%pi-app-plan-pause-pending? app))
  (when (path-dir? (path out-dir))
    (path-rmdir out-dir)
  ) ;when
) ;let*

(check-report)
