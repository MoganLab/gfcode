;; login-selector-selected-provider
;; 查询登录供应商选择器当前选中的供应商。
;; 语法
;; ----
;; (login-selector-selected-provider comp)
;; 参数
;; ----
;; comp : login-selector?，登录供应商选择器。
;; 返回值
;; ----
;; string 或 #f，当前条目的供应商 ID；无选中条目时为 #f。
(import (liii check)
  (liii tempfile)
  (liii tui component)
  (gfcode app interactive login-selector)
) ;import
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (dir)
    (let ((sel (make-login-selector values
                 values
                 :config-dir dir
                 :providers  '("deepseek" "kimi-coding")
               ) ;make-login-selector
          ) ;sel
         ) ;
      (check (login-selector-selected-provider sel) => "deepseek")
      (component-handle-input sel 'down)
      (check (login-selector-selected-provider sel) => "kimi-coding")
      (component-handle-input sel 'enter)
      (check (login-selector-selected-provider sel) => "api_key")
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
