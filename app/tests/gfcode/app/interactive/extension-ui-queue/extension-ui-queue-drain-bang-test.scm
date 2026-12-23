;; extension-ui-queue-drain!
;; 前台选择器空闲时按先进先出顺序安装队列中的请求，选择器激活时保留队列。
;;
;; 语法
;; ----
;; (extension-ui-queue-drain! app)
;;
;; 参数
;; ----
;; app : pi-app 交互应用实例
;;
;; 返回值
;; ----
;; 无指定返回值。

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
    (lambda ()
      (set! installed (cons 'second installed))
      (%pi-app-active-selector-set! app #f)
    ) ;lambda
    answers
  ) ;extension-ui-queue-add!
  (extension-ui-queue-drain! app)
  (check installed => '())
  (%pi-app-active-selector-set! app #f)
  (extension-ui-queue-drain! app)
  (check (reverse installed) => '(first second))
  (extension-ui-queue-drain! app)
  (check (reverse installed) => '(first second))
) ;let*

(check-report)
