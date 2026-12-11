;; browser-login
;; 用本地站点和虚拟终端验证浏览器 OAuth 双入口。
;;
;; 语法
;; ----
;; gf test code/tests/e2e/browser-login-test.scm
;;
;; 参数
;; ----
;; 无。测试创建独立临时配置目录。
;;
;; 返回值
;; ----
;; 验证两入口共享凭证，拒绝授权和落盘失败返回非零。
(import (liii check)
  (liii sys)
  (liii subprocess)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii json)
  (liii pi code config model-files)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(check-set-mode! 'report-failed)

(define (output-safe? proc)
  (let loop
    ((prev ""))
    (let ((part (process-read proc)))
      (or (eof-object? part)
        (let ((s (string-append prev part)))
          (and (not (string-contains? s "fixture-access-"))
            (not (string-contains? s "fixture-refresh"))
            (not (string-contains? s "/callback?"))
            (loop
              (substring s (max 0 (- (string-length s) 20)))
            ) ;loop
          ) ;and
        ) ;let
      ) ;or
    ) ;let
  ) ;let
) ;define
(with-temp-dir
  (lambda (dir)
    (let* ((client (fixture "browser-login-client.scm"))
           (env `(("GF_CONFIG_DIR" . ,dir)
                  ("BROWSER"
                   . ,(string-append "\"" (executable) "\" \"" client "\"")))
           ) ;env
           (login '("pi" "auth" "login" "--provider" "gfcode-go-cn"))
          ) ;
      (define (run args expected)
        (let ((p (process-spawn (cons (executable) args)
                   :cwd    test-root
                   :env    env
                   :stdout 'pipe
                   :stderr 'stdout
                 ) ;process-spawn
              ) ;p
             ) ;
          (dynamic-wind (lambda () #f)
            (lambda ()
              (let ((rc (process-wait p 20000)))
                (unless rc
                  (error "login test process timed out")
                ) ;unless
                (check rc => expected)
                (check-true (output-safe? p))
              ) ;let
            ) ;lambda
            (lambda () (stop-child p))
          ) ;dynamic-wind
        ) ;let
      ) ;define
      (define stale (path-join dir "models/gfcode-go-cn/retired/not-the-id.json"))
      (define (seed!)
        (path-mkdir (path-parent stale) :parents #t :exist-ok #t)
        (path-write-text stale "{\"id\":\"removed\"}")
      ) ;define
      (define (count!)
        (string->number (path-read-text (path-join dir "count")))
      ) ;define
      (with-site dir
        (lambda (site)
          (path-mkdir (path-join dir "models"))
          (path-write-text (path-join dir "models/gfcode-go-cn.json")
            (json->string (list (cons "baseUrl" site)))
          ) ;path-write-text
          (run (append login '("--key" "x")) 1)
          (seed!)
          (run (append login '("--oauth")) 0)
          (check-false (path-exists? (path-parent stale)))
          (check (count!) => 1)
          (check (path-read-text (path-join dir "catalog-count")) => "1")
          (check (json-ref (%model-file dir "gfcode-go-cn" "fixture/id") "api")
            =>
            "openai-completions"
          ) ;check
          (run (list client "tui") 0)
          (check (count!) => 2)
          (check (path-read-text (path-join dir "catalog-count")) => "2")
          (seed!)
          (run (list client "reload") 0)
          (check-true (path-exists? stale))
          (run (list client "manual") 0)
          (check-false (path-exists? (path-parent stale)))
          (run (list client "read") 0)
          (path-write-text (path-join dir "deny") "1")
          (run (append login '("--oauth")) 1)
          (check (count!) => 2)
          (path-unlink (path-join dir "deny"))
          (path-unlink (path-join dir "auth.json"))
          (path-mkdir (path-join dir "auth.json"))
          (run (append login '("--oauth")) 1)
          (check (count!) => 3)
          (check (path-read-text (path-join dir "catalog-count")) => "3")
        ) ;lambda
      ) ;with-site
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
