;; pi-oauth-browser-authorization
;; 生成本轮授权参数；可按 RFC 7636 验证浏览器收到的 challenge。
;;
;; 语法
;; ----
;; (pi-oauth-browser-authorization site redirect-uri)
;;
;; 参数
;; ----
;; site : 已验证的站点基址；redirect-uri : 本轮监听地址。
;;
;; 返回值
;; ----
;; 含 state、verifier、url 的关联表，原始 verifier 不出现在 URL 中。

(import (scheme base)
  (liii check)
  (liii string)
  (liii pi ai auth oauth authorization-code)
) ;import
(check-set-mode! 'report-failed)

(define (start)
  (pi-oauth-browser-authorization "https://example.org"
    "http://127.0.0.1:1234/callback"
  ) ;pi-oauth-browser-authorization
) ;define

(define a (start))

(define b (start))

(define (field k obj)
  (cdr (assq k obj))
) ;define
(check-false (equal? (field 'state a) (field 'verifier a)))
(check-false (equal? (field 'state a) (field 'state b)))
(check-false (equal? (field 'verifier a) (field 'verifier b)))
(check (string-length (field 'verifier a)) => 43)
(check-false (string-contains? (field 'url a) (field 'verifier a)))
(check (field 'url a)
  =>
  (string-append "https://example.org/oauth2-login.html?response_type=code&client_id=gfcode-client&scope=gfcode&redirect_uri=http%3A%2F%2F127.0.0.1%3A1234%2Fcallback&state="
    (field 'state a)
    "&code_challenge="
    (pi-oauth-pkce-challenge (field 'verifier a))
    "&code_challenge_method=S256"
  ) ;string-append
) ;check

(check-report)
