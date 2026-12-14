;; login-selector-method-mode?
;; 判断选择器是否处于登录或目录同步的二级选择态。
;;
;; 语法
;; ----
;; (login-selector-method-mode? comp) -> boolean?
;;
;; 参数
;; ----
;; comp : login-selector?
;; 登录供应商选择器。
;;
;; 返回值
;; ----
;; boolean?
;; 选中登记了 OAuth 或目录同步的 provider 后为 #t；
;; Esc 返回供应商列表后为 #f。

(import (scheme base)
  (liii check)
  (liii string)
  (liii list)
  (liii tui component)
  (gfcode app interactive login-selector)
) ;import

(check-set-mode! 'report-failed)

(define (make-sel on-method)
  (make-login-selector (lambda (p) #f)
    (lambda () #f)
    :config-dir       "/tmp/gf-nonexistent-cfg"
    :on-select-method on-method
  ) ;make-login-selector
) ;define

;; 初始为供应商列表态
(let ((sel (make-sel (lambda (p m) #f))))
  (check-false (login-selector-method-mode? sel))
  ;; 搜索 kimi 并回车：进入二级选择
  (for-each (lambda (c) (component-handle-input sel c)) '(#\k #\i #\m #\i))
  (component-handle-input sel 'enter)
  (check-true (login-selector-method-mode? sel))
  ;; Esc 返回供应商列表
  (component-handle-input sel 'escape)
  (check-false (login-selector-method-mode? sel))
) ;let

;; 二级选择：down + enter 选 OAuth；enter 直接选 API Key
(let ((picked '()))
  (let ((sel
          (make-sel
            (lambda (p m) (set! picked (cons (list p m) picked)))
          ) ;make-sel
        ) ;sel
        (type-kimi
          (lambda (s)
            (for-each (lambda (c) (component-handle-input s c)) '(#\k #\i #\m
                                                                  #\i))
          ) ;lambda
        ) ;type-kimi
       ) ;
    (type-kimi sel)
    (component-handle-input sel 'enter)
    (component-handle-input sel 'down)
    (component-handle-input sel 'enter)
    (check picked => '(("kimi-coding" "oauth")))
  ) ;let
) ;let

(let ((picked '()))
  (let ((sel (make-sel (lambda (p m) (set! picked (cons (list p m) picked))))))
    (for-each (lambda (c) (component-handle-input sel c)) '(#\k #\i #\m #\i))
    (component-handle-input sel 'enter)
    (component-handle-input sel 'enter)
    (check picked => '(("kimi-coding" "api_key")))
  ) ;let
) ;let

;; DeepSeek 未保存 Key 时只有 API Key；不直接进入输入框，也没有 OAuth。
(let ((selected #f))
  (let ((sel (make-sel (lambda (p m) (set! selected (list p m))))))
    (for-each (lambda (c) (component-handle-input sel c)) '(#\d #\e #\e #\p))
    (component-handle-input sel 'enter)
    (check-true (login-selector-method-mode? sel))
    (let ((menu (string-join (component-render sel 90) "\n")))
      (check-true (string-contains? menu "API Key"))
      (check-false (string-contains? menu "OAuth"))
      (check-false (string-contains? menu "同步模型列表"))
    ) ;let
    (component-handle-input sel 'enter)
    (check selected => '("deepseek" "api_key"))
  ) ;let
) ;let

;; Qwen Token Plan 未保存 Key 时同样只有 API Key，没有 OAuth。
(let ((selected #f))
  (let ((sel (make-sel (lambda (p m) (set! selected (list p m))))))
    (for-each (lambda (c) (component-handle-input sel c)) '(#\q #\w #\e #\n))
    (component-handle-input sel 'enter)
    (check-true (login-selector-method-mode? sel))
    (let ((menu (string-join (component-render sel 90) "\n")))
      (check-true (string-contains? menu "API Key"))
      (check-false (string-contains? menu "OAuth"))
      (check-false (string-contains? menu "同步模型列表"))
    ) ;let
    (component-handle-input sel 'enter)
    (check selected => '("qwen-token-plan-cn" "api_key"))
  ) ;let
) ;let

(check-report)
