;; headless-login
;; 通过虚拟终端、真实 worker 和本地站点验证无图形化授权与回调启动失败兜底。
;;
;; 语法
;; ----
;; gf test code/tests/e2e/headless-login-test.scm
;;
;; 参数
;; ----
;; 无。独立配置目录，浏览器替身只记录是否被错误启动。
;;
;; 返回值
;; ----
;; 两种填回方式和普通 OAuth 兜底均只换码和同步一次；拒绝、取消和超时保留旧凭证。
(import (scheme base)
  (liii check)
  (liii sys)
  (liii subprocess)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii json)
  (liii pi ai auth)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(check-set-mode! 'report-failed)

(define (run! dir action)
  (let* ((client (fixture "browser-login-client.scm"))
         (browser (string-append "\"" (executable) "\" \"" client "\""))
         (env `(("GF_CONFIG_DIR" . ,dir) ("BROWSER" . ,browser)))
         (command
           (if (equal? action "headless-fallback")
             (list (executable) "-I" (path->string (path-join dir "app")) client action)
             (list (executable) client action)
           ) ;if
         ) ;command
         (p (process-spawn command :cwd test-root :env env :stdout 'pipe :stderr 'stdout)
         ) ;p
        ) ;
    (dynamic-wind (lambda () #f)
      (lambda ()
        (unless (equal? (process-wait p 25000) 0)
          (error "headless subprocess failed" action)
        ) ;unless
        (check-true (eof-object? (process-read p)))
        (check-false (path-exists? (path-join dir "opened")))
      ) ;lambda
      (lambda () (stop-child p))
    ) ;dynamic-wind
  ) ;let*
) ;define

(define (exercise dir site)
  (define auth (path-join dir "auth.json"))
  (define (check-counts tokens catalogs)
    (check (path-read-text (path-join dir "count")) => (number->string tokens))
    (check (path-read-text (path-join dir "catalog-count"))
      =>
      (number->string catalogs)
    ) ;check
  ) ;define
  (define (success! action n)
    (run! dir action)
    (check-counts n n)
    (check-true (equal? (pi-resolve-provider-key "gfcode-go-cn" (pi-load-auth dir) '() dir)
                  (string-append "fixture-access-" (number->string n))
                ) ;equal?
    ) ;check-true
  ) ;define
  (path-mkdir (path-join dir "models"))
  (path-write-text (path-join dir "models/gfcode-go-cn.json")
    (json->string (list (cons "baseUrl" site)))
  ) ;path-write-text
  (path-write-text (path-join dir "headless") "1")
  (success! "headless-receipt" 1)
  (success! "headless-fields" 2)
  ;; 在隔离的加载路径中保留真实授权逻辑，但缺少相邻的 loopback.scm，模拟取端口失败。
  (let ((lib "app/gfcode/app/auth/browser-oauth.scm"))
    (path-mkdir (path-parent (path-join dir lib)) :parents #t)
    (check-true (path-copy (path-join test-root lib) (path-join dir lib)))
    (success! "headless-fallback" 3)
  ) ;let
  (let ((before (path-read-text auth)))
    (for-each
      (lambda (action)
        (run! dir action)
        (check-counts 3 3)
        (check-true (equal? before (path-read-text auth)))
      ) ;lambda
      '("headless-cancel" "headless-timeout")
    ) ;for-each
    ;; 服务端判定已消费或过期只能通过换码得知，不应重放或继续同步。
    (path-write-text (path-join dir "expired-code") "1")
    (run! dir "headless-rejected")
    (check-counts 4 3)
    (check-true (equal? before (path-read-text auth)))
  ) ;let
) ;define

(with-temp-dir
  (lambda (dir) (with-site dir (lambda (site) (exercise dir site))))
) ;with-temp-dir

(check-report)
