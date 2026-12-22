;; pi-app-open-plan-review!
;; 安装只读计划预览组件：阅读计划全文时后台任务继续运行。预览不可取消
;; （Esc 被忽略），Enter 进入两选项菜单（返回对话 / 暂停执行）。菜单 Esc
;; 返回对话不中止后台任务，仅“暂停”才中止。组件数据标记为 'plan-review，
;; 通过 on-choice 回调交付选择结果（取消为 #f，确认选择为对应选项 alist）。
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
;; 选择回调，取消时收到 #f，确认时收到 back 或 pause 选项。
;;
;; 返回值
;; ----
;; 未指定；安装选择器后由前台渲染接管。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii tui)
  (liii pi agent queue)
  (gfcode view theme)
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

;; 打开预览：激活 plan-review 组件；预览不可取消（Esc 被忽略），
;; Enter 进入菜单后 Esc 返回对话（回调收到 #f），不中止任务
(let* ((app (make-app)) (q (pi-app-queue app)) (cell (vector #f)))
  (pi-queue-set-busy! q)
  (pi-app-open-plan-review! app
    '("# 计划" "Plan:" "1. 步骤")
    (lambda (choice) (vector-set! cell 0 choice))
  ) ;pi-app-open-plan-review!
  (check-true (pi-app-plan-review-active? app))
  ;; Esc 被预览忽略，回看仍激活
  (pi-app-handle-input! app 'escape)
  (check-true (pi-app-plan-review-active? app))
  (check (vector-ref cell 0) => #f)
  ;; Enter 进入菜单，Esc 返回对话，回调收到 #f
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-plan-review-active? app))
  (check (vector-ref cell 0) => #f)
  (check-true (pi-queue-busy? q))
) ;let*

;; 只读回看复用 Markdown 高亮与翻页；滚动后进入菜单仍从首选项开始，Esc 取消。
(let* ((app (make-app))
       (lines (cons "# 计划" (map number->string (iota 39 2))))
       (result 'pending)
      ) ;
  (define (render)
    (component-render (pi-app-active-selector app) 90)
  ) ;define
  (pi-queue-set-busy! (pi-app-queue app))
  (pi-app-open-plan-review! app lines (lambda (choice) (set! result choice)))
  (check-true (string-contains? (list-ref (render) 4) %fg-warning))
  (pi-app-handle-input! app 'page-down)
  ;; plan.md 全屏隐藏应用页脚，90×32 全屏 body=23，max-off=17；翻页 clamp 到末页，首行跳到第 18 项
  (check (list-ref (render) 4) => "18")
  (pi-app-handle-input! app 'enter)
  (check-true (pi-app-plan-review-active? app))
  (check-true (string-contains? (list-ref (render) 4) %fg-accent))
  (check result => 'pending)
  (pi-app-handle-input! app 'escape)
  (check result => #f)
  (check-false (pi-app-plan-review-active? app))
  (check-true (pi-queue-busy? (pi-app-queue app)))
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
