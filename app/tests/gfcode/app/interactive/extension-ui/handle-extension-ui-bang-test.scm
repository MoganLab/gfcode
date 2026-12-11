;; handle-extension-ui!
;; 在前台处理扩展交互，但不向聊天队列提交输入。
;;
;; 语法
;; ----
;; (handle-extension-ui! app key title value)
;;
;; 参数
;; ----
;; app：交互应用；key：select/editor/status/widget；title 为标题或键，value 为选项、文本或 #f。
;;
;; 返回值
;; ----
;; 通过通道发送选择或文本；取消为 #f。状态与组件按键覆盖，传 #f 移除。
(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii tui component)
  (gfcode app interactive views theme)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (state (%pi-app-extension-ui app))
       (answers (vector-ref state 0))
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
  (check (map cdr (vector-ref state 1)) => '(("two")))
  (handle-extension-ui! app 'widget "progress" #f)
  (check (vector-ref state 1) => '())
) ;let*

(check-report)
