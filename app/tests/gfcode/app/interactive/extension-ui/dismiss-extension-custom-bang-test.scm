;; dismiss-extension-custom!
;; 退出清理时结算仍挂载在屏幕上的扩展自定义组件。
;;
;; 语法
;; ----
;; (dismiss-extension-custom! app)
;;
;; 参数
;; ----
;; app : pi-app 交互应用实例。
;;
;; 返回值
;; ----
;; #t/#f 存在扩展自定义组件并触发其完成回调时返回 #t，否则返回 #f。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii pi code core extensions render)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive run)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

;; 无活动选择器：返回 #f
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check (dismiss-extension-custom! app) => #f)
) ;let

;; 挂载扩展自定义组件：触发 done 结算并清除活动选择器
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (register-extension-component-factory!
    (make-extension-component-factory "dismiss-test-factory"
      :make
      (lambda (args done)
        (make-extension-component
          :render       (lambda (w) '("d"))
          :handle-input (lambda (k) #t)
        ) ;make-extension-component
      ) ;lambda
    ) ;make-extension-component-factory
  ) ;register-extension-component-factory!
  (handle-extension-custom! app "d1" "dismiss-test-factory" '())
  (check-true (not (eq? (pi-app-active-selector app) #f)))
  (check (dismiss-extension-custom! app) => #t)
  (check (pi-app-active-selector app) => #f)
  (check (chan-recv! answers 100 'no-msg) => #f)
) ;let*

;; 退出时必须先清空排队请求，不能在释放自定义组件后重新安装下一项。
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (active (make-chan 1))
       (queued (make-chan 1))
      ) ;
  (handle-extension-custom! app "active" "dismiss-test-factory" '() active)
  (handle-extension-custom! app "queued" "dismiss-test-factory" '() queued)
  (%pi-app-exit-requested-set! app #t)
  (check (pi-app-run app "" '() (lambda () #f)) => #t)
  (check (chan-try-recv! queued 'missing) => 'extension-ui-shutdown-dismiss)
  (check (pi-app-active-selector app) => #f)
) ;let*

(check-report)
