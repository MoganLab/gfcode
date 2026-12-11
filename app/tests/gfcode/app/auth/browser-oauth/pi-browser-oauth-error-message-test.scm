;; pi-browser-oauth-error-message
;; 将浏览器 OAuth 错误转换为 CLI 和 TUI 共用的安全诊断。
;;
;; 语法
;; ----
;; (pi-browser-oauth-error-message tag details)
;;
;; 参数
;; ----
;; tag : 捕获的错误类型。details : 异常详情，不可直接显示。
;;
;; 返回值
;; ----
;; string，描述失败阶段；HTTP 错误只显示合法状态码。
(import (liii check) (liii string) (gfcode app auth browser-oauth))
(check-set-mode! 'report-failed)

(define secret "SENSITIVE-FIXTURE")
(for-each
  (lambda (entry)
    (let ((msg (pi-browser-oauth-error-message (car entry) (list secret 403 secret))))
      (check-true (string-contains? msg (cdr entry)))
      (check-false (string-contains? msg secret))
    ) ;let
  ) ;lambda
  '((oauth-site-error . "baseUrl")
    (oauth-spawn-error . "start the local")
    (oauth-port-error . "valid port")
    (oauth-pipe-error . "input pipe")
    (oauth-prepare-error . "authorization URL")
    (oauth-denied . "provider returned")
    (oauth-timeout . "timed out")
    (oauth-cancelled . "cancelled")
    (oauth-callback-error . "local listener stopped")
    (oauth-http-error . "HTTP 403")
    (oauth-response-error . "invalid credential response")
    (oauth-save-error . "save")
    (oauth-transport-error . "reach the token endpoint")
    (unexpected . "internal error"))
) ;for-each
(check-false (string-contains? (pi-browser-oauth-error-message 'oauth-http-error (list secret secret))
               secret
             ) ;string-contains?
) ;check-false

(check-report)
