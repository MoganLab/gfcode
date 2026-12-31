;; extension-ui-queue-dismiss!
;; 清空队列并向所有等待请求的通道发送指定的取消通知，可重复安全调用。
;;
;; 语法
;; ----
;; (extension-ui-queue-dismiss! app [result])
;;
;; 参数
;; ----
;; app : pi-app 交互应用实例
;; result : 默认 #f，退出时传入关闭标记以区别于普通取消。
;;
;; 返回值
;; ----
;; 无指定返回值。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-queue)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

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
  (extension-ui-queue-add! app (lambda () #t) answers)
  (extension-ui-queue-dismiss! app 'extension-ui-shutdown-dismiss)
  (check (chan-try-recv! answers 'missing) => 'extension-ui-shutdown-dismiss)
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
  (extension-ui-queue-dismiss! app)
  (check (chan-try-recv! answers 'missing) => 'missing)
) ;let*

(check-report)
