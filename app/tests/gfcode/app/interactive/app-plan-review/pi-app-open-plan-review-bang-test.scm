;; pi-app-open-plan-review!
;; 安装只读计划预览组件：阅读计划全文时后台任务继续运行，Enter 进入
;; 两选项菜单（返回对话 / 暂停执行）。返回对话与 Esc 不中止后台任务，
;; 仅“暂停”才中止。组件数据标记为 'plan-review，通过 on-choice 回调
;; 交付选择结果（返回对话为 #f，暂停为对应选项 alist）。
;;
;; 语法
;; ----
;; (pi-app-open-plan-review! app lines on-choice)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; lines : list?
;; 计划快照行列表，作为只读预览正文。
;;
;; on-choice : procedure?
;; 选择回调，收到 #f 表示返回对话，收到选项 alist 表示暂停。
;;
;; 返回值
;; ----
;; 未指定；安装选择器后由前台渲染接管。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (liii pi agent queue)
  (liii pi code core extensions)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-plan-review)
) ;import
(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32))
) ;define

(define (captured)
  (let ((cell (vector #f)))
    (values (lambda (choice) (vector-set! cell 0 choice))
      (lambda () (vector-ref cell 0))
    ) ;values
  ) ;let
) ;define

;; 打开预览：激活 plan-review 组件，Esc 关闭后回调收到 #f，不中止任务
(let* ((app (make-app))
       (q (pi-app-queue app))
       (on-choice (vector (lambda (c) #t)))
       (box (vector #f))
      ) ;
  (pi-queue-set-busy! q)
  (vector-set! box 0 (lambda (c) (vector-set! box 0 c)))
  (let ((cb (vector-ref box 0)))
    (pi-app-open-plan-review! app '("# 计划" "Plan:" "1. 步骤") cb)
    (vector-set! box 0 cb)
  ) ;let
  (check-true (pi-app-plan-review-active? app))
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-plan-review-active? app))
  (check-true (pi-queue-busy? q))
) ;let*

;; Enter 进入选项菜单，再 Enter 选择“返回对话”：回调收到首选项，关闭组件
(let* ((app (make-app)) (q (pi-app-queue app)) (cell (vector #f)))
  (pi-queue-set-busy! q)
  (pi-app-open-plan-review! app
    '("# 计划")
    (lambda (choice) (vector-set! cell 0 choice))
  ) ;pi-app-open-plan-review!
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'enter)
  (check-false (pi-app-plan-review-active? app))
  (check-true (pair? (vector-ref cell 0)))
  (check (cdr (assoc "value" (vector-ref cell 0))) => "back")
  (check-true (pi-queue-busy? q))
) ;let*

;; 选项菜单中选择“暂停”：回调收到 pause 选项
(let* ((app (make-app)) (q (pi-app-queue app)) (cell (vector #f)))
  (pi-queue-set-busy! q)
  (pi-app-open-plan-review! app
    '("# 计划")
    (lambda (choice) (vector-set! cell 0 choice))
  ) ;pi-app-open-plan-review!
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'down)
  (pi-app-handle-input! app 'enter)
  (check-false (pi-app-plan-review-active? app))
  (check (cdr (assoc "value" (vector-ref cell 0))) => "pause")
) ;let*

(check-report)
