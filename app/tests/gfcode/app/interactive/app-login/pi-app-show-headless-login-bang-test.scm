;; pi-app-show-headless-login!
;; 真实 worker 在私有通道传递链接和输入；撤销或替换后旧轮次不再生效。
;;
;; 语法
;; ----
;; (pi-app-show-headless-login! app provider [config-dir])
;;
;; 参数
;; ----
;; app 为交互实例，provider 仅支持 gfcode-go-cn；config-dir 为独立配置目录。
;;
;; 返回值
;; ----
;; 挂载表单并启动 worker。其他 provider 报错；取消、结束、替换时释放本轮资源。
(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (liii string)
  (liii go)
  (liii tui)
  (liii pi ai auth)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-login)
  (gfcode app interactive headless-login)
) ;import
(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (define app
      (make-pi-app
        :terminal (make-virtual-terminal :width 90 :height 24)
        :handler  (lambda args #t)
        :provider "deepseek"
        :model    "unchanged"
      ) ;make-pi-app
    ) ;define
    (define (start!)
      (pi-app-show-headless-login! app "gfcode-go-cn" dir)
      (let* ((view (pi-app-active-selector app))
             (id (headless-login-id view))
             (ev (chan-recv! (pi-app-event-chan app) 8000 #f))
            ) ;
        (check-true (headless-login? view))
        (check ev => (list 'headless_login id 'waiting))
        (%login-event! app ev)
        (check-true (string-starts? (headless-login-url view)
                      "https://example.org/oauth2-login.html?"
                    ) ;string-starts?
        ) ;check-true
        view
      ) ;let*
    ) ;define
    (define (finish! view)
      (let ((ev (chan-recv! (pi-app-event-chan app) 8000 #f)))
        (check (list (car ev) (cadr ev) (caddr ev))
          =>
          (list 'headless_login (headless-login-id view) 'done)
        ) ;check
        (%login-event! app ev)
      ) ;let
      (check-false (headless-login-url view))
    ) ;define
    (path-mkdir (path-join dir "models"))
    (path-write-text (path-join dir "models/gfcode-go-cn.json")
      "{\"baseUrl\":\"https://example.org\"}"
    ) ;path-write-text
    (check-catch 'pi-app-show-headless-login!
      (pi-app-show-headless-login! app "deepseek" dir)
    ) ;check-catch
    (let* ((old (start!)) (id (headless-login-id old)))
      (pi-app-handle-input! app "gf1.invalid")
      (pi-app-handle-input! app 'enter)
      (let ((ev (chan-recv! (pi-app-event-chan app) 3000 #f)))
        (check ev => (list 'headless_login id 'invalid))
        (%login-event! app ev)
      ) ;let
      (check (editor-history-list (pi-app-editor app)) => '())
      (check (editor-text (pi-app-editor app)) => "")
      (pi-app-submit-login! app "/login")
      (let ((next (pi-app-active-selector app)))
        (finish! old)
        (%login-event! app (list 'headless_login id 'done #t))
        (check-true (eq? next (pi-app-active-selector app)))
      ) ;let
      (let ((new (start!)))
        (check-false (equal? id (headless-login-id new)))
        (%login-event! app (list 'headless_login id 'done #t))
        (check-true (eq? new (pi-app-active-selector app)))
        (pi-app-handle-input! app 'escape)
        (finish! new)
        (check-false (pi-app-active-selector app))
      ) ;let
    ) ;let*
    (check (pi-load-auth dir) => '())
  ) ;lambda
) ;with-temp-dir

(check-report)
