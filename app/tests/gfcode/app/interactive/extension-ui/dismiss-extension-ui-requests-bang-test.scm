;; dismiss-extension-ui-requests!
;; 退出清理时结算挂载及排队中的 select/editor/preview 请求。
;;
;; 语法
;; ----
;; (dismiss-extension-ui-requests! app)
;;
;; 参数
;; ----
;; app : pi-app 交互应用实例。
;;
;; 返回值
;; ----
;; 始终返回 #t；扩展请求存在时回传关闭标记（区别于普通 Esc 的 #f）、关闭选择器并保证完成回调只执行一次。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive run)
) ;import
(check-set-mode! 'report-failed)

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (app msg) #t)
            ) ;make-pi-app
       ) ;app
       (answers (make-chan 1))
      ) ;
  (handle-extension-ui! app 'select "choose" '("one" "two") answers)
  (check-true (not (eq? (pi-app-active-selector app) #f)))
  (check (dismiss-extension-ui-requests! app) => #t)
  (check (pi-app-active-selector app) => #f)
  (let ((reply (chan-recv! answers 1000 'missing)))
    (check-false (eq? reply #f))
    (check-false (eq? reply 'missing))
  ) ;let
  (check (dismiss-extension-ui-requests! app) => #t)
  (check (chan-try-recv! answers 'missing) => 'missing)
) ;let*

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (first (make-chan 1))
       (second (make-chan 1))
       (third (make-chan 1))
      ) ;
  (handle-extension-ui! app 'preview "Code Review" '("line") first)
  (handle-extension-ui! app 'select "menu" '("a") second)
  (handle-extension-ui! app 'editor "edit" "" third)
  (dismiss-extension-ui-requests! app)
  (check (pi-app-active-selector app) => #f)
  (for-each (lambda (reply)
              (check (chan-try-recv! reply 'missing) => 'extension-ui-shutdown-dismiss)
            ) ;lambda
    (list first second third)
  ) ;for-each
) ;let*

;; 实际退出路径：退出标志使主循环进入 dynamic-wind 清理并结算挂起请求
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda (app msg) #t)))
       (answers (make-chan 1))
      ) ;
  (handle-extension-ui! app 'select "choose" '("one" "two") answers)
  (%pi-app-exit-requested-set! app #t)
  (check (pi-app-run app "" '() (lambda () #f)) => #t)
  (let ((reply (chan-recv! answers 1000 'missing)))
    (check-false (eq? reply #f))
    (check-false (eq? reply 'missing))
  ) ;let
  (check (pi-app-active-selector app) => #f)
) ;let*

(check-report)
