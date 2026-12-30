;; register-extension-ui-slot-release-hook!
;; 注册前台选择器释放（从非空变为 #f）时触发的扩展 UI 队列排空钩子。
;;
;; 语法
;; ----
;; (register-extension-ui-slot-release-hook! proc)
;;
;; 参数
;; ----
;; proc : 接收 app 的过程；重复注册覆盖旧钩子。
;;
;; 返回值
;; ----
;; #t

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive extension-ui-queue)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

(define (make-fg)
  (make-component :render (lambda (comp w) '("foreground"))
    :handle-input (lambda (comp k) #t)
  ) ;make-component
) ;define

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)
              :handler (lambda (app msg) #t)))
       (model-reply (make-chan 1))
       (preview-reply (make-chan 1)))
  (%pi-app-active-selector-set! app (make-fg))
  (handle-extension-ui! app 'preview "Code Review · Enter 选择修复" '("detail") preview-reply)
  (check (chan-try-recv! preview-reply 'missing) => 'missing)
  (check-true (component? (pi-app-active-selector app)))
  (%pi-app-active-selector-set! app #f)
  (check-true (component? (pi-app-active-selector app)))
  (pi-app-handle-input! app 'enter)
  (check (chan-recv! preview-reply 1000 'missing) => #t)
) ;let*

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)
            :handler (lambda (app msg) #t))))
  (%pi-app-active-selector-set! app (make-fg))
  (let ((called '()))
    (register-extension-ui-slot-release-hook! (lambda (a) (set! called (cons a called))))
    (check (register-extension-ui-slot-release-hook! (lambda (a) (set! called (list 'new)))) => #t)
    (%pi-app-active-selector-set! app #f)
    (check called => '(new))
    (register-extension-ui-slot-release-hook! extension-ui-queue-drain!)
  ) ;let
) ;let*

(check-report)
