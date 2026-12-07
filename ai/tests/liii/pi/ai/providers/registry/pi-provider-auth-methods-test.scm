;; pi-provider-auth-methods
;; 查询认证能力，不改变订阅标识与登录列表。
;;
;; 语法
;; ----
;; (pi-provider-auth-methods provider)
;;
;; 参数
;; ----
;; provider : string 或 symbol，服务商标识。
;;
;; 返回值
;; ----
;; 认证方式的符号列表；未注册时为空。

(import (liii check) (liii pi ai providers registry))
(check-set-mode! 'report-failed)
(check (pi-provider-auth-methods 'gfcode-go-cn) => '(browser-oauth))
(check (pi-provider-auth-methods "kimi-coding") => '(api-key device-code))
(check (pi-provider-auth-methods "deepseek") => '(api-key))
(check (pi-provider-auth-methods 'unknown) => '())
(check-false (pi-provider-oauth "gfcode-go-cn"))
(check-true (pair? (member "gfcode-go-cn" PI_SUPPORTED_PROVIDERS)))

(check-report)
