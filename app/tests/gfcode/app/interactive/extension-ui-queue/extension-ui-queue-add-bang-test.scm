;; extension-ui-queue-add!
;; 将待处理的扩展交互请求追加到队列末尾，不立即安装。
;;
;; 语法
;; ----
;; (extension-ui-queue-add! app install answers)
;;
;; 参数
;; ----
;; app : pi-app 交互应用实例
;; install : 无参安装过程
;; answers : 回答通道
;;
;; 返回值
;; ----
;; 无指定返回值。请求按先进先出顺序追加到队列。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui-queue)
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
      ) ;
  (%pi-app-active-selector-set! app
    (make-component
      :render       (lambda (comp w) '("foreground"))
      :handle-input (lambda (comp k) #t)
    ) ;make-component
  ) ;%pi-app-active-selector-set!
  (extension-ui-queue-add! app
    (lambda () (set! installed (cons 'first installed)))
    answers
  ) ;extension-ui-queue-add!
  (extension-ui-queue-add! app
    (lambda () (set! installed (cons 'second installed)))
    answers
  ) ;extension-ui-queue-add!
  (check installed => '())
  (check (chan-try-recv! answers 'missing) => 'missing)
) ;let*

(check-report)
