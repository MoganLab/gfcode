;; handle-extension-ui!
;; 在前台处理扩展交互，但不向聊天队列提交输入。
;;
;; 语法
;; ----
;; (handle-extension-ui! app key title value [options])
;;
;; 参数
;; ----
;; app：交互应用；key：select/editor/status/widget；title 为标题或键；
;; value 为选项、文本或 #f；options 为可选 alist，widget 请求识别
;; (placement . aboveEditor)/(placement . belowEditor)，缺省或未知归入旧式布局，
;; 其余 key 忽略 options。
;;
;; 返回值
;; ----
;; 通过通道发送选择或文本；取消为 #f。状态与组件按键覆盖，传 #f 移除（无论是否带 placement）。
;; 执行计划时只展示待办项，plan-mode-preview 仅缓存全文供 /plan 回看。
(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii tui component)
  (gfcode app interactive views theme)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (state (%pi-app-extension-ui app))
       (answers (extension-ui-state-answers state))
      ) ;
  (define (highlighted? label)
    (let ((line (string-append %fg-accent " → " label %ansi-reset)))
      (if (member line (component-render (pi-app-active-selector app) 80)) #t #f)
    ) ;let
  ) ;define
  (handle-extension-ui! app 'select "choose" '("one" "two"))
  (check (highlighted? "one") => #t)
  (pi-app-handle-input! app 'down)
  (check (highlighted? "one") => #f)
  (check (highlighted? "two") => #t)
  (pi-app-handle-input! app 'enter)
  (check (chan-try-recv! answers 'missing) => "two")
  (handle-extension-ui! app 'editor "edit" "")
  (pi-app-handle-input! app 'enter)
  (check (chan-try-recv! answers 'missing) => "")
  (handle-extension-ui! app 'editor "edit" "text")
  (pi-app-handle-input! app 'escape)
  (check (chan-try-recv! answers 'missing) => #f)
  (handle-extension-ui! app 'widget "progress" '("one"))
  (handle-extension-ui! app 'widget "progress" '("two"))
  (check (extension-ui-state-values state) => '(("two")))
  (handle-extension-ui! app 'widget "progress" #f)
  (check (extension-ui-state-values state) => '())
  (let ((todos '("1. ☐ 检查文件" "2. ☐ 运行测试"))
        (plan '("# 计划" "说明" "Plan:" "1. 检查文件" "2. 运行测试"))
       ) ;
    (handle-extension-ui! app 'widget "plan-mode" todos)
    (handle-extension-ui! app 'widget "plan-mode-preview" plan)
    (check (extension-ui-state-values state) => (list todos))
    (check (%pi-app-plan-snapshot app) => plan)
    (handle-extension-ui! app 'widget "plan-mode-preview" #f)
    (check (%pi-app-plan-snapshot app) => #f)
    (check (extension-ui-state-values state) => (list todos))
  ) ;let
  ;; todos-snapshot Widget 仅同步结构化详情快照，不渲染为普通 Widget
  (handle-extension-ui! app
    'widget
    "todos-snapshot"
    '(((id . 3) (title . "修复") (status . pending)))
  ) ;handle-extension-ui!
  (check (pair? (%pi-app-todos-snapshot app)) => #t)
  (check (extension-ui-state-ref state 'widget "todos-snapshot") => #f)
  (handle-extension-ui! app 'widget "todos-snapshot" #f)
  (check (%pi-app-todos-snapshot app) => #f)
  ;; status 值必须是字符串或 #f；非字符串非 #f 的值在落库前被跳过并提示，
  ;; 避免渲染时 display-width 触发类型错误导致事件循环崩溃。
  (check (catch #t
           (lambda () (handle-extension-ui! app 'status "review-mode" 42) #f)
           (lambda args #t)
         ) ;catch
    =>
    #f
  ) ;check
  (check (extension-ui-state-ref state 'status "review-mode") => #f)
) ;let*

(check-report)
