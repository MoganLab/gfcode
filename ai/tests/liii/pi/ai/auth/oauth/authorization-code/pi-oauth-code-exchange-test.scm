;; pi-oauth-code-exchange
;; 用授权码与原始回调地址换取内存中的 OAuth 凭据。
;;
;; 语法
;; ----
;; (pi-oauth-code-exchange site code redirect verifier [post])
;;
;; 参数
;; ----
;; site、code、redirect、verifier 为字符串；post 为测试传输替身。
;;
;; 返回值
;; ----
;; OAuth 凭据，过期时间按 epoch 毫秒；响应非法时抛脱敏错误。

(import (liii check)
  (liii pi ai auth oauth authorization-code)
  (liii pi ai config credential)
  (liii pi ai time)
) ;import
(check-set-mode! 'report-failed)

(define t0 (pi-current-time-millis))

(define (post url . options)
  (check url => "https://example.org/api/v1/oauth2/token")
  (check (cdr (memq :data options))
    =>
    '("grant_type=authorization_code&code=a%2Bb%26&redirect_uri=http%3A%2F%2F127.0.0.1%3A456%2Fcallback&client_id=gfcode-client&code_verifier=v%3D"
      :headers          (("Content-Type" . "application/x-www-form-urlencoded"))
      :timeout          30
      :follow-redirects #f)
  ) ;check
  (hash-table 'status-code
    200
    'text
    "{\"access_token\":\"a\",\"refresh_token\":\"r\",\"expires_in\":60}"
  ) ;hash-table
) ;define

(define c
  (pi-oauth-code-exchange "https://example.org" "a+b&"
    "http://127.0.0.1:456/callback" "v=" post
  ) ;pi-oauth-code-exchange
) ;define
(check (pi-credential-access c) => "a")
(check (pi-credential-refresh c) => "r")
(check-true (<= (+ t0 60000) (pi-credential-expires c) (+ (pi-current-time-millis) 60000))
) ;check-true

(check-report)
