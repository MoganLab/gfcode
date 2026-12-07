;; pi-oauth-challenge
;; 计算 PKCE S256 挑战值。
;;
;; 语法
;; ----
;; (pi-oauth-challenge verifier)
;;
;; 参数
;; ----
;; verifier : ASCII 验证串。
;;
;; 返回值
;; ----
;; SHA-256 原始摘要的不带填充 base64url 字符串。

(import (liii check) (liii pi ai auth oauth browser))
(check-set-mode! 'report-failed)
(check (pi-oauth-challenge "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
  =>
  "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
) ;check

(check-report)
