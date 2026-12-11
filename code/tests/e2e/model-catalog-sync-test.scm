;; model-catalog-sync
;; 真实传输的重定向、体积与超时边界，仅使用回环地址和临时凭据。
;;
;; 语法
;; ----
;; gf test code/tests/e2e/model-catalog-sync-test.scm
;; 参数
;; ----
;; 无。
;; 返回值
;; ----
;; 请求不跟随重定向；超限和超时均保留凭据且不写模型。
(import (liii check)
  (liii tempfile)
  (liii path)
  (liii json)
  (liii pi ai auth)
  (liii pi code config model-catalog-sync)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(check-set-mode! 'report-failed)
(for-each
  (lambda (scenario)
    (with-temp-dir
      (lambda (dir)
        (with-site dir
          (lambda (site)
            (path-mkdir (path-join dir "models"))
            (path-write-text (path-join dir "models/gfcode-go-cn.json")
              (json->string `(("baseUrl" . ,site)))
            ) ;path-write-text
            (path-write-text (path-join dir "scenario") scenario)
            (pi-save-auth-oauth! "gfcode-go-cn" "fixture-access-0"
              "fixture-refresh" 9999999999999 site dir
            ) ;pi-save-auth-oauth!
            (let ((before (path-read-text (path-join dir "auth.json"))))
              (check-catch 'catalog-error (pi-sync-model-catalog! dir '()))
              (check (path-read-text (path-join dir "catalog-count")) => "1")
              (check-false (path-exists? (path-join dir "followed")))
              (check-false (path-exists? (path-join dir "models/gfcode-go-cn")))
              (check (path-read-text (path-join dir "auth.json")) => before)
            ) ;let
          ) ;lambda
        ) ;with-site
      ) ;lambda
    ) ;with-temp-dir
  ) ;lambda
  '("redirect" "large" "timeout")
) ;for-each

(check-report)
