;; pi-oauth-code-refresh
;; 刷新令牌，不泄露表单或响应内容。
;;
;; 语法
;; ----
;; (pi-oauth-code-refresh site refresh-token [post])
;;
;; 参数
;; ----
;; site 与 refresh-token 是字符串，post 可替换请求传输。
;;
;; 返回值
;; ----
;; 凭据或分类异常；不跟随跳转，不自动重试。

(import (liii check) (liii pi ai auth oauth authorization-code))
(check-set-mode! 'report-failed)

(define (request status text)
  (pi-oauth-code-refresh "http://127.0.0.1"
    "r+=&"
    (lambda (url . options)
      (check (cadr (memq :data options))
        =>
        "grant_type=refresh_token&refresh_token=r%2B%3D%26&client_id=gfcode-client"
      ) ;check
      (check (cadr (memq :follow-redirects options)) => #f)
      (hash-table 'status-code status 'text text)
    ) ;lambda
  ) ;pi-oauth-code-refresh
) ;define
(check-catch 'oauth-http-error (request 307 "private"))
(check-catch 'oauth-http-error (request 401 "private"))
(check-catch 'oauth-invalid-refresh
  (request 400 "{\"error\":\"invalid_grant\"}")
) ;check-catch
(for-each (lambda (status)
            (check-catch 'oauth-http-error (request status "{\"error\":\"invalid_grant\"}"))
          ) ;lambda
  '(429 500)
) ;for-each
(for-each (lambda (s) (check-catch 'oauth-response-error (request 200 s)))
  '("not-json" "{}"
    "{\"access_token\":\"a\",\"refresh_token\":\"r\",\"expires_in\":0}"
    "{\"access_token\":\"\",\"refresh_token\":\"r\",\"expires_in\":1}")
) ;for-each
(check-catch 'oauth-transport-error
  (pi-oauth-code-refresh "http://localhost" "r" (lambda args (error "private")))
) ;check-catch

(check-report)
