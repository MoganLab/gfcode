;; register-extension-ui-slot-release-hook!
;; 注册前台选择器释放（从非空变为 #f）时触发的扩展 UI 队列排空钩子。
;;
;; 语法
;; ----
;; (register-extension-ui-slot-release-hook! proc)
;;
;; 参数
;; ----
;; proc : 接收 app 的过程；支持追加多个钩子，重复注册同一过程不重复添加；单钩子异常不影响其他钩子执行与前台选择器重置。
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
  (make-component
    :render       (lambda (comp w) '("foreground"))
    :handle-input (lambda (comp k) #t)
  ) ;make-component
) ;define

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (app msg) #t)
            ) ;make-pi-app
       ) ;app
       (model-reply (make-chan 1))
       (preview-reply (make-chan 1))
      ) ;
  (%pi-app-active-selector-set! app (make-fg))
  (handle-extension-ui! app
    'preview
    "Code Review · Enter 选择修复"
    '("detail")
    preview-reply
  ) ;handle-extension-ui!
  (check (chan-try-recv! preview-reply 'missing) => 'missing)
  (check-true (component? (pi-app-active-selector app)))
  (%pi-app-active-selector-set! app #f)
  (check-true (component? (pi-app-active-selector app)))
  (pi-app-handle-input! app 'enter)
  (check (chan-recv! preview-reply 1000 'missing) => #t)
) ;let*

(let ((app (make-pi-app
             :terminal (make-virtual-terminal :width 80 :height 24)
             :handler  (lambda (app msg) #t)
           ) ;make-pi-app
      ) ;app
     ) ;
  (%pi-app-active-selector-set! app (make-fg))
  (let ((called '()))
    (define (h1 a)
      (set! called (cons 'h1 called))
    ) ;define
    (define (h2 a)
      (set! called (cons 'h2 called))
    ) ;define
    (dynamic-wind (lambda ()
                    (register-extension-ui-slot-release-hook! h1)
                    (register-extension-ui-slot-release-hook! h2)
                    (check (register-extension-ui-slot-release-hook! h1) => #t)
                  ) ;lambda
      (lambda () (%pi-app-active-selector-set! app #f) (check called => '(h2 h1)))
      (lambda ()
        (unregister-extension-ui-slot-release-hook! h1)
        (unregister-extension-ui-slot-release-hook! h2)
      ) ;lambda
    ) ;dynamic-wind
  ) ;let
) ;let

(let ((app (make-pi-app
             :terminal (make-virtual-terminal :width 80 :height 24)
             :handler  (lambda (app msg) #t)
           ) ;make-pi-app
      ) ;app
     ) ;
  (%pi-app-active-selector-set! app (make-fg))
  (let ((called '()))
    (define (bad a)
      (error 'hook-error "boom")
    ) ;define
    (define (good a)
      (set! called (cons 'good called))
    ) ;define
    (dynamic-wind (lambda ()
                    (register-extension-ui-slot-release-hook! bad)
                    (register-extension-ui-slot-release-hook! good)
                  ) ;lambda
      (lambda ()
        (%pi-app-active-selector-set! app #f)
        (check called => '(good))
        (check (pi-app-active-selector app) => #f)
      ) ;lambda
      (lambda ()
        (unregister-extension-ui-slot-release-hook! bad)
        (unregister-extension-ui-slot-release-hook! good)
      ) ;lambda
    ) ;dynamic-wind
  ) ;let
) ;let

(check-report)
