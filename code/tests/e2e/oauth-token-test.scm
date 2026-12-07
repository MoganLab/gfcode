;; oauth-token
;; 本地 token 端点验证真实 URL 编码表单与 HTTP 请求。
;;
;; 语法
;; ----
;; gf test oauth-token-test.scm
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 换码与刷新返回内存中的凭据，不访问外部站点。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii subprocess)
  (liii pi ai auth oauth browser)
  (liii pi ai config credential)
) ;import
(check-set-mode! 'report-failed)

(define stub
  (if (file-exists? "tests/e2e/oauth-token-stub.py")
    "tests/e2e/oauth-token-stub.py"
    "code/tests/e2e/oauth-token-stub.py"
  ) ;if
) ;define
(let ((proc (process-spawn (list "python3" stub) :stdout 'pipe)))
  (dynamic-wind (lambda () #f)
    (lambda ()
      (let* ((site (string-append "http://127.0.0.1:" (process-read-line proc)))
             (c (pi-oauth-exchange site "one+&" "http://127.0.0.1:7777/callback" "verifier"))
             (r (pi-oauth-refresh site (pi-credential-refresh c)))
            ) ;
        (check (pi-credential-access r) => "access")
      ) ;let*
    ) ;lambda
    (lambda () (process-kill proc) (process-wait proc) (process-close proc))
  ) ;dynamic-wind
) ;let

(check-report)
