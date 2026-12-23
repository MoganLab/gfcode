;; handle-extension-custom!
;; 前台处理通用 custom UI 请求：解析命名工厂构造组件并挂载为活动选择器。
;;
;; 语法
;; ----
;; (handle-extension-custom! app id factory-name args)
;;
;; 参数
;; ----
;; app：交互应用实例；id：请求 ID；factory-name：组件工厂名；args：可序列化参数。
;;
;; 返回值
;; ----
;; 未显式返回；用户完成或取消后向前台回答通道回传原始答案向量或 #f；
;; 工厂抛异常或返回非 <extension-component> 值时回传 #f，清理活动选择器并显示提示。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii pi code core extensions render)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

;; 只测试前台组件，不启动 display、agent 和 bash worker。

(define (make-test-app)
  (make-pi-app
    :terminal     (make-virtual-terminal :width 80 :height 24)
    :handler      (lambda (app msg) #t)
    :bash-handler (lambda (cmd) (values "" 0))
  ) ;make-pi-app
) ;define

(register-extension-component-factory!
  (make-extension-component-factory "test-custom-factory"
    :make
    (lambda (args done)
      (make-extension-component
        :render (lambda (w) (list "custom" (object->string args)))
        :handle-input
        (lambda (key)
          (cond ((eq? key 'enter) (done '(answered)))
                ((eq? key 'escape) (done #f))
          ) ;cond
          #t
        ) ;lambda
      ) ;make-extension-component
    ) ;lambda
  ) ;make-extension-component-factory
) ;register-extension-component-factory!

;; Enter 完成：挂载选择器并回传原始答案
(let* ((app (make-test-app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-custom! app "c1" "test-custom-factory" '(1 2))
  (check-true (not (eq? (pi-app-active-selector app) #f)))
  (pi-app-handle-input! app 'enter)
  (check (chan-recv! answers 100 #f) => '(answered))
  (check (pi-app-active-selector app) => #f)
) ;let*

;; done 回调为一次性：重复触发只回传一次答案，不重复清理后续选择器
(let* ((app (make-test-app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (register-extension-component-factory!
    (make-extension-component-factory "test-double-done-factory"
      :make
      (lambda (args done)
        (make-extension-component
          :render (lambda (w) '("double"))
          :handle-input
          (lambda (key) (when (eq? key 'enter) (done '(first)) (done '(second))) #t)
        ) ;make-extension-component
      ) ;lambda
    ) ;make-extension-component-factory
  ) ;register-extension-component-factory!
  (handle-extension-custom! app "c1b" "test-double-done-factory" '())
  (pi-app-handle-input! app 'enter)
  (check (chan-recv! answers 100 #f) => '(first))
  (check (chan-try-recv! answers 'missing) => 'missing)
  (check (pi-app-active-selector app) => #f)
) ;let*

;; Esc 取消：回传 #f
(let* ((app (make-test-app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-custom! app "c2" "test-custom-factory" '())
  (pi-app-handle-input! app 'escape)
  (check (chan-recv! answers 100 #f) => #f)
  (check (pi-app-active-selector app) => #f)
) ;let*

;; 预览完成与 question 请求重叠时排队，关闭预览后自动展示，不返回 #f
(let* ((app (make-test-app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" '("step"))
  (handle-extension-custom! app "c-queued" "test-custom-factory" '(queued))
  (check (chan-try-recv! answers 'missing) => 'missing)
  (pi-app-handle-input! app 'enter)
  (check (chan-recv! answers 1000 #f) => #t)
  (check (car (component-render (pi-app-active-selector app) 80)) => "custom")
  (pi-app-handle-input! app 'enter)
  (check (chan-recv! answers 1000 #f) => '(answered))
) ;let*

;; 未知工厂名：直接回传 #f，不挂载组件
(let* ((app (make-test-app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-custom! app "c3" "no-such-factory" '())
  (check (chan-recv! answers 100 #f) => #f)
  (check (pi-app-active-selector app) => #f)
) ;let*

(register-extension-component-factory! (make-extension-component-factory "test-throwing-factory"
                                         :make
                                         (lambda (args done) (error "boom"))
                                       ) ;make-extension-component-factory
) ;register-extension-component-factory!

(register-extension-component-factory! (make-extension-component-factory "test-invalid-factory"
                                         :make
                                         (lambda (args done) "not-a-component")
                                       ) ;make-extension-component-factory
) ;register-extension-component-factory!

(register-extension-component-factory! (make-extension-component-factory "test-no-render-factory"
                                         :make
                                         (lambda (args done) (make-extension-component))
                                       ) ;make-extension-component-factory
) ;register-extension-component-factory!

(register-extension-component-factory!
  (make-extension-component-factory "test-sync-done-factory"
    :make
    (lambda (args done)
      (done '(sync))
      (make-extension-component :render (lambda (w) '("sync")))
    ) ;lambda
  ) ;make-extension-component-factory
) ;register-extension-component-factory!

;; 工厂返回前同步调用 done：答案已回传，工厂返回的组件不再被安装
(let* ((app (make-test-app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-custom! app "c6" "test-sync-done-factory" '())
  (check (chan-recv! answers 1000 'missing) => '(sync))
  (check (pi-app-active-selector app) => #f)
) ;let*

;; 工厂抛异常：回传 #f，不遗留 active selector，并显示可读错误提示
(let* ((app (make-test-app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (check (handle-extension-custom! app "c4" "test-throwing-factory" '()) => #t)
  (check (chan-recv! answers 1000 'timeout) => #f)
  (check (pi-app-active-selector app) => #f)
  (check-true (string? (pi-app-flash-message app)))
) ;let*

;; 工厂返回非法组件：回传 #f，不遗留 active selector
(let* ((app (make-test-app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (check (handle-extension-custom! app "c5" "test-invalid-factory" '()) => #t)
  (check (chan-recv! answers 1000 'timeout) => #f)
  (check (pi-app-active-selector app) => #f)
  (check-true (string? (pi-app-flash-message app)))
) ;let*

;; 工厂返回无 render 访问器的扩展组件：视为非法，回传 #f，不挂载组件
(let* ((app (make-test-app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (check (handle-extension-custom! app "c7" "test-no-render-factory" '()) => #t)
  (check (chan-recv! answers 1000 'timeout) => #f)
  (check (pi-app-active-selector app) => #f)
  (check-true (string? (pi-app-flash-message app)))
) ;let*

(check-report)
