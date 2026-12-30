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
;; (placement . aboveEditor)/(placement . belowEditor)，缺省或未知归入旧式布局。
;; select 支持 ((escape . #f))：隐藏 Esc cancel 提示并忽略 Esc（Ctrl+C 仍可用）；
;; 可与回答通道以任意顺序传入，普通 select 缺省保留 Esc cancel 提示与 Esc 取消。
;;
;; 返回值
;; ----
;; 通过通道发送选择或文本；取消为 #f。状态与组件按键覆盖，传 #f 移除（无论是否带 placement）。
;; 执行计划时只展示待办项，plan-mode-preview 仅缓存全文供 /plan 回看。
(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (liii tui component)
  (gfcode app interactive views theme)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive extension-ui-queue)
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
  (let* ((reply (make-chan 1)) (options '((escape . #f))))
    (handle-extension-ui! app 'select "Review fix" '("one" "two") options reply)
    (let ((rendered (component-render (pi-app-active-selector app) 80)))
      (check-false (any (lambda (l) (string-contains? l "Esc cancel")) rendered))
      (check-true (any (lambda (l) (string-contains? l "Enter select")) rendered))
    ) ;let
    (pi-app-handle-input! app 'down)
    (pi-app-handle-input! app 'escape)
    (pi-app-handle-input! app 'escape)
    (check-true (component? (pi-app-active-selector app)))
    (check (chan-try-recv! reply 'missing) => 'missing)
    (check-true (extension-ui-escape-disabled? (pi-app-active-selector app)))
    (pi-app-handle-input! app 'enter)
    (check (chan-recv! reply 1000 'missing) => "two")
    (check-false (extension-ui-escape-disabled? (pi-app-active-selector app)))
  ) ;let*
  (let ((reply (make-chan 1)))
    (handle-extension-ui! app 'select "normal" '("one" "two") reply)
    (check-true
      (let ((rendered (component-render (pi-app-active-selector app) 80)))
        (and (any (lambda (l) (string-contains? l "Esc cancel")) rendered) #t)
      ) ;let
    ) ;check-true
    (pi-app-handle-input! app 'escape)
    (check (chan-recv! reply 1000 'missing) => #f)
  ) ;let
  (let ((reply (make-chan 1)))
    (handle-extension-ui! app
      'select
      "ctrl-c"
      '("one" "two")
      '((escape . #f))
      reply
    ) ;handle-extension-ui!
    (pi-app-handle-input! app 'ctrl-c)
    (check (chan-recv! reply 1000 'missing) => #f)
  ) ;let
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
  (handle-extension-ui! app 'set-editor-text "prefilled text" #f)
  (check (editor-text (pi-app-editor app)) => "prefilled text")
  (handle-extension-ui! app 'set-editor-text "" #f)
  (check (editor-text (pi-app-editor app)) => "")
  (let* ((reply (make-chan 1)) (err-buf (open-output-string)) (orig-err *stderr*))
    (dynamic-wind (lambda () (set! *stderr* err-buf))
      (lambda ()
        (handle-extension-ui! app
          'select
          "bad-hint"
          '("a")
          '((escape-hint . 123))
          reply
        ) ;handle-extension-ui!
        (check (chan-recv! reply 1000 'missing) => #f)
        (check (chan-try-recv! reply 'empty) => 'empty)
        (check (get-output-string err-buf) => "")
        (check-true (string-contains? (pi-app-flash-message app) "Extension UI error:"))
      ) ;lambda
      (lambda () (set! *stderr* orig-err))
    ) ;dynamic-wind
  ) ;let*
  (let* ((reply (make-chan 1)) (err-buf (open-output-string)) (orig-err *stderr*))
    (extension-ui-queue-add! app
      (lambda () (error 'simulated-drain-error "boom"))
      (make-chan 1)
    ) ;extension-ui-queue-add!
    (dynamic-wind (lambda () (set! *stderr* err-buf))
      (lambda ()
        (handle-extension-ui! app 'preview "broken" 12345 reply)
        (check (chan-recv! reply 1000 'missing) => #f)
        (check (chan-try-recv! reply 'empty) => 'empty)
        (check (get-output-string err-buf) => "")
      ) ;lambda
      (lambda () (set! *stderr* orig-err))
    ) ;dynamic-wind
  ) ;let*
) ;let*

(check-report)
