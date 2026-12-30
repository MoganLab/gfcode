;; unregister-extension-ui-slot-release-hook!
;; 注销前台选择器释放时触发的扩展 UI 队列排空钩子。
;;
;; 语法
;; ----
;; (unregister-extension-ui-slot-release-hook! proc)
;;
;; 参数
;; ----
;; proc : 已注册的回调过程。
;;
;; 返回值
;; ----
;; #t

(import (scheme base)
  (liii check)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

(define (make-fg)
  (make-component
    :render       (lambda (comp w) '("fg"))
    :handle-input (lambda (comp k) #t)
  ) ;make-component
) ;define

(let ((app (make-pi-app
             :terminal (make-virtual-terminal :width 80 :height 24)
             :handler  (lambda (app msg) #t)
           ) ;make-pi-app
      ) ;app
      (called '())
     ) ;
  (define (hook1 a)
    (set! called (cons 'h1 called))
  ) ;define
  (define (hook2 a)
    (set! called (cons 'h2 called))
  ) ;define
  (register-extension-ui-slot-release-hook! hook1)
  (register-extension-ui-slot-release-hook! hook2)
  (check (unregister-extension-ui-slot-release-hook! hook1) => #t)
  (%pi-app-active-selector-set! app (make-fg))
  (%pi-app-active-selector-set! app #f)
  (check called => '(h2))
  (check (unregister-extension-ui-slot-release-hook! hook2) => #t)
  (set! called '())
  (%pi-app-active-selector-set! app (make-fg))
  (%pi-app-active-selector-set! app #f)
  (check called => '())
) ;let

(check-report)
