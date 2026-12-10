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
  (liii sys)
  (liii path)
  (liii pi ai auth oauth authorization-code)
  (liii pi ai config credential)
  (only (liii pi code config) pi-missing-credential-msg)
  (liii tempfile)
  (liii json)
  (liii pi ai auth)
  (liii pi ai auth oauth store)
  (liii pi ai auth oauth resolve)
  (liii pi ai config runtime)
  (liii pi code config oauth-hook)
) ;import
(check-set-mode! 'report-failed)

(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(with-site "protocol"
  (lambda (site)
    (let* ((c (pi-oauth-code-exchange site "one+&"
                "http://127.0.0.1:7777/callback" "verifier"
              ) ;pi-oauth-code-exchange
           ) ;c
           (r (pi-oauth-code-refresh site (pi-credential-refresh c)))
          ) ;
      (check (pi-credential-access r) => "access")
    ) ;let*
  ) ;lambda
) ;with-site

(define provider "gfcode-go-cn")

(define (exercise mode site dir)
  (let ((file (path-join dir "models/gfcode-go-cn.json")))
    (path-mkdir (path-parent file))
    (path-write-text file (json->string (list (cons "baseUrl" site))))
    (pi-save-auth-oauth! provider "old" "refresh+&" 1 site dir)
    (let* ((cfg (pi-sync-oauth-refresh-hook (make-pi-config :config-dir dir :provider provider))
           ) ;cfg
           (request (pi-cfg-ref cfg 'request-oauth-key))
           (force (pi-cfg-ref cfg 'refresh-oauth-key))
           (store (pi-cfg-ref cfg 'oauth-store))
          ) ;
      (check (pi-missing-credential-msg cfg) => #f)
      (path-write-text file "{}")
      (check (pi-missing-credential-msg cfg)
        =>
        "OAuth login for gfcode-go-cn does not match the current site. Use /login to sign in again with OAuth."
      ) ;check
      (check (request cfg) => #f)
      (check (force cfg "old") => #f)
      (check (pi-credential-access (pi-oauth-store-ref store provider)) => "old")
      (path-write-text file (json->string (list (cons "baseUrl" site))))
      (let* ((result (request cfg))
             (memory (pi-oauth-store-ref store provider))
             (disk (pi-find-oauth-credential provider (pi-load-auth dir)))
            ) ;
        (cond ((equal? mode "protocol")
               (check result => "access")
               (check (pi-credential-access disk) => result)
               (check (pi-credential-region memory) => site)
               (check (pi-credential-region disk) => site)
              ) ;
              ((equal? mode "refresh-revoked")
               (check result => #f)
               (check memory => #f)
               (check disk => #f)
              ) ;
              (else (check result => #f)
                (check (pi-credential-access memory) => "old")
                (check (pi-credential-refresh disk) => "refresh+&")
              ) ;else
        ) ;cond
      ) ;let*
    ) ;let*
  ) ;let
) ;define
(for-each
  (lambda (mode)
    (with-site mode
      (lambda (site) (with-temp-dir (lambda (dir) (exercise mode site dir))))
    ) ;with-site
  ) ;lambda
  '("protocol" "refresh-revoked" "refresh-unavailable")
) ;for-each

(check-report)
