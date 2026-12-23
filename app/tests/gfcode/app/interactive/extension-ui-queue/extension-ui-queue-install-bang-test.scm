;; extension-ui-queue-install!
;; 前台无选择器时直接安装请求，有选择器时挂起视图安装或排队等待。
;;
;; 语法
;; ----
;; (extension-ui-queue-install! app install answers)
;;
;; 参数
;; ----
;; app : pi-app 交互应用实例
;; install : 无参安装过程
;; answers : 回答通道
;;
;; 返回值
;; ----
;; 无指定返回值。前台选择器被占用且无法挂起时请求进入队列。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-queue)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (app msg) #t)
            ) ;make-pi-app
       ) ;app
       (installed '())
       (answers (make-chan 2))
      ) ;
  (extension-ui-queue-install! app
    (lambda () (set! installed (cons 'direct installed)))
    answers
  ) ;extension-ui-queue-install!
  (check installed => '(direct))
  (handle-extension-ui! app 'select "first" '("a" "b"))
  (extension-ui-queue-install! app
    (lambda () (set! installed (cons 'queued installed)))
    answers
  ) ;extension-ui-queue-install!
  (check (chan-try-recv! answers 'missing) => 'missing)
  (extension-ui-queue-drain! app)
  (check installed => '(direct))
) ;let*

(check-report)
