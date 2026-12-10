;; pi-go-oauth-login-message
;; 预检 OAuth 请求路径，不联网刷新。
;;
;; 语法
;; ----
;; (pi-go-oauth-login-message cfg dir)
;;
;; 参数
;; ----
;; cfg : 请求配置；dir : 当前配置目录。
;;
;; 返回值
;; ----
;; #f 表示可交给请求层；否则为 OAuth 登录提示。
(import (liii check) (liii pi code config oauth-hook))
(check-set-mode! 'report-failed)
(check (pi-go-oauth-login-message '() ".")
  =>
  "No OAuth credentials for gfcode-go-cn. Use /login to sign in with OAuth."
) ;check

(check-report)
