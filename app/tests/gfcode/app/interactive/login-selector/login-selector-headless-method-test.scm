;; make-login-selector（无图形化界面选项）
;; 验证 gfcode-go-cn 二级菜单新增 OAuth（无图形化界面）选项，其他 provider 不受影响。
;;
;; 语法
;; ----
;; (make-login-selector on-select on-cancel :current provider :on-select-method cb)
;;
;; 参数
;; ----
;; on-select、on-cancel 为回调；:current 指定预选 provider；:on-select-method 接收 (provider method)。
;;
;; 返回值
;; ----
;; component?；仅 gfcode-go-cn 二级菜单同时出现 OAuth 与 OAuth（无图形化界面），
;; 默认选中 OAuth；其他 provider 不增加该选项。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tempfile)
  (liii tui component)
  (gfcode app interactive login-selector)
) ;import
(check-set-mode! 'report-failed)

(define (render-menu selector)
  (string-join (component-render selector 90) "\n")
) ;define

;; 1. gfcode-go-cn 二级菜单：第一项仍为 OAuth，新增 OAuth（无图形化界面）
(let* ((picked '())
       (selector
         (make-login-selector (lambda (p) #f)
           (lambda () #f)
           :current "gfcode-go-cn"
           :on-select-method
           (lambda (p m) (set! picked (cons (list p m) picked)))
         ) ;make-login-selector
       ) ;selector
      ) ;
  (component-handle-input selector 'enter)
  (check-true (login-selector-method-mode? selector))
  (let ((menu (render-menu selector)))
    (check-true (string-contains? menu "OAuth"))
    (check-true (string-contains? menu "OAuth（无图形化界面）"))
    (check-true (string-contains? menu "gfcode-go-cn"))
  ) ;let
  ;; 默认选中第一项 OAuth
  (component-handle-input selector 'enter)
  (check (car picked) => '("gfcode-go-cn" "oauth"))
) ;let*

;; 2. 下移后选 OAuth（无图形化界面）：on-select-method 收到 oauth-headless
(let* ((picked '())
       (selector
         (make-login-selector (lambda (p) #f)
           (lambda () #f)
           :current "gfcode-go-cn"
           :on-select-method
           (lambda (p m) (set! picked (cons (list p m) picked)))
         ) ;make-login-selector
       ) ;selector
      ) ;
  (component-handle-input selector 'enter)
  (component-handle-input selector 'down)
  (component-handle-input selector 'enter)
  (check (car picked) => '("gfcode-go-cn" "oauth-headless"))
) ;let*

;; 3. kimi-coding 二级菜单不出现无图形化界面选项
(let* ((picked '())
       (selector
         (make-login-selector (lambda (p) #f)
           (lambda () #f)
           :current "kimi-coding"
           :on-select-method
           (lambda (p m) (set! picked (cons (list p m) picked)))
         ) ;make-login-selector
       ) ;selector
      ) ;
  (for-each (lambda (c) (component-handle-input selector c)) '(#\k #\i #\m #\i))
  (component-handle-input selector 'enter)
  (check-true (login-selector-method-mode? selector))
  (let ((menu (render-menu selector)))
    (check-false (string-contains? menu "无图形化界面"))
  ) ;let
) ;let*

;; 4. deepseek 二级菜单不出现无图形化界面选项
(let ((selector (make-login-selector (lambda (p) #f)
                  (lambda () #f)
                  :current          "deepseek"
                  :on-select-method (lambda (p m) #f)
                ) ;make-login-selector
      ) ;selector
     ) ;
  (for-each (lambda (c) (component-handle-input selector c)) '(#\d #\e #\e #\p))
  (component-handle-input selector 'enter)
  (let ((menu (render-menu selector)))
    (check-false (string-contains? menu "无图形化界面"))
  ) ;let
) ;let

(with-temp-dir
  (lambda (dir)
    (let* ((picked #f)
           (selector (make-login-selector (lambda (p) #f)
                       (lambda () #f)
                       :config-dir       dir
                       :initial-method   "gfcode-go-cn"
                       :probe            (lambda (provider kind) "current")
                       :on-select-method (lambda (p m) (set! picked m))
                     ) ;make-login-selector
           ) ;selector
          ) ;
      (check-false (string-contains? (render-menu selector) "同步模型列表"))
      (%login-selector-ready! selector "gfcode-go-cn" 'oauth "stale")
      (check-false (string-contains? (render-menu selector) "同步模型列表"))
      (%login-selector-ready! selector "gfcode-go-cn" 'oauth "current")
      (check-true (string-contains? (render-menu selector) "同步模型列表"))
      (for-each (lambda (key) (component-handle-input selector key))
        '(down down enter)
      ) ;for-each
      (check picked => "sync")
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
