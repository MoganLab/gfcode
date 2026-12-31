;; extension-ui-queue
;; 扩展交互请求的 FIFO 队列：前台选择器空闲时接续展示，退出时取消所有等待请求。
;;
;; 语法
;; ----
;; (extension-ui-queue-add! app install answers)
;; (extension-ui-queue-drain! app)
;; (extension-ui-queue-dismiss! app)
;;
;; 参数
;; ----
;; app : pi-app 交互应用实例；install : 无参安装过程；answers : 回答通道。
;;
;; 返回值
;; ----
;; 无指定返回值。选择器激活时 drain 保留队列；空闲时按 FIFO 安装请求。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii tui component)
  (liii string)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive extension-ui-queue)
  (gfcode app interactive app-thinking)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (app msg) #t)
            ) ;make-pi-app
       ) ;app
       (installed '())
       (answers (make-chan 2))
       (foreground (make-component
                     :render       (lambda (comp w) '("foreground"))
                     :handle-input (lambda (comp k) #t)
                   ) ;make-component
       ) ;foreground
      ) ;
  (%pi-app-active-selector-set! app foreground)
  (extension-ui-queue-add! app
    (lambda () (set! installed (cons 'first installed)))
    answers
  ) ;extension-ui-queue-add!
  (extension-ui-queue-add! app
    (lambda () (set! installed (cons 'second installed)))
    answers
  ) ;extension-ui-queue-add!
  (extension-ui-queue-drain! app)
  (check installed => '())
  (%pi-app-active-selector-set! app #f)
  (extension-ui-queue-drain! app)
  (check (reverse installed) => '(first second))
  (check (chan-try-recv! answers 'missing) => 'missing)
) ;let*

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (app msg) #t)
            ) ;make-pi-app
       ) ;app
       (answers (make-chan 1))
      ) ;
  (extension-ui-queue-add! app (lambda () #t) answers)
  (extension-ui-queue-dismiss! app)
  (check (chan-recv! answers 1000 'missing) => #f)
  (extension-ui-queue-dismiss! app)
  (check (chan-try-recv! answers 'missing) => 'missing)
) ;let*

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (app msg) #t)
            ) ;make-pi-app
       ) ;app
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-ui! app 'select "first" '("a" "b"))
  (handle-extension-ui! app 'preview "plan.md" '("line"))
  (check (chan-try-recv! answers 'missing) => 'missing)
  (pi-app-handle-input! app 'enter)
  (check (chan-try-recv! answers 'missing) => "a")
  (check-true (component? (pi-app-active-selector app)))
  (pi-app-handle-input! app 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (app msg) #t)
            ) ;make-pi-app
       ) ;app
       (model-reply (make-chan 1))
       (preview-reply (make-chan 1))
      ) ;
  (handle-extension-ui! app 'select "模型" '("model-a" "model-b") model-reply)
  (handle-extension-ui! app
    'preview
    "Code Review · Enter 选择修复"
    '("问题详情")
    preview-reply
  ) ;handle-extension-ui!
  (check (chan-try-recv! preview-reply 'missing) => 'missing)
  (pi-app-close-selector! app)
  (check-true (component? (pi-app-active-selector app)))
  (check (chan-try-recv! preview-reply 'missing) => 'missing)
  (pi-app-handle-input! app 'enter)
  (check (chan-recv! preview-reply 1000 'missing) => #t)
  (check (chan-try-recv! model-reply 'missing) => 'missing)
) ;let*

(check-report)
