;; pi-oauth-pkce-challenge
;; 计算 PKCE S256 挑战值。
;;
;; 语法
;; ----
;; (pi-oauth-pkce-challenge verifier)
;;
;; 参数
;; ----
;; verifier : ASCII 验证串。
;;
;; 返回值
;; ----
;; URI helpers.

(import (liii check) (liii pi ai auth oauth authorization-code))
(check-set-mode! 'report-failed)
(check (pi-oauth-pkce-challenge "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
  =>
  "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
) ;check

(check-report)
