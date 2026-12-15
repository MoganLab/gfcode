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
  (liii time)
  (liii tempfile)
  (liii path)
  (liii json)
  (liii pi ai auth)
  (liii pi ai config runtime)
  (liii pi code config oauth-hook)
  (liii pi code config model-files)
  (liii pi code config model-catalog-sync)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(load (fixture "catalog-format-support.scm"))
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

(with-temp-dir
  (lambda (dir)
    (with-site dir
      (lambda (site)
        (define stale (path-join dir "models/gfcode-go-cn/legacy/Old.json"))
        (path-mkdir (path-parent stale) :parents #t)
        (path-write-text stale "{\"id\":\"Fixture/id\",\"contextWindow\":90}")
        (path-write-text (path-join (path-parent stale) "same.json")
          "{\"id\":\"fixture/id\",\"contextWindow\":32,\"maxTokens\":8,\"thinkingLevelMap\":{\"high\":\"high\",\"max\":null}}"
        ) ;path-write-text
        (path-write-text (path-join dir "models/gfcode-go-cn.json")
          (json->string `(("baseUrl" . ,site)))
        ) ;path-write-text
        (pi-save-auth-oauth! "gfcode-go-cn" "expired" "fixture-refresh" 1 site dir)
        (let* ((cfg
                 (pi-sync-oauth-refresh-hook `((provider . "gfcode-go-cn")
                                               (config-dir . ,dir)))
               ) ;cfg
               (key (pi-cfg-ref cfg 'request-oauth-key))
              ) ;
          (check (key cfg) => "fixture-access-1")
          (check (key cfg) => "fixture-access-1")
          (check (path-read-text (path-join dir "count")) => "1")
          (check-false (path-exists? (path-parent stale)))
          (check-true (path-exists? (path-join dir "models/gfcode-go-cn/fixture/id.json"))
          ) ;check-true
          (check-false (path-exists? (path-join dir "models/gfcode-go-cn/test.json")))
          (check (and (path-exists? (path-join dir "catalog-count"))
                   (path-read-text (path-join dir "catalog-count"))
                 ) ;and
            =>
            "1"
          ) ;check
          (let ((m (%model-file dir "gfcode-go-cn" "fixture/id")))
            (check (json-ref m "contextWindow") => 32)
            (check (json-ref m "maxTokens") => 8)
            (check (json-ref m "thinkingLevelMap") => '(("high" . "high")
                                                        ("max" . null)))
            (check-false (json-ref m "reasoning"))
          ) ;let
        ) ;let*
      ) ;lambda
    ) ;with-site
  ) ;lambda
) ;with-temp-dir

(define (concurrent-requests dir)
  (define (spawn name)
    (process-spawn (list (executable) (fixture "browser-login-client.scm") name)
      :cwd test-root
      :env `(("GF_CONFIG_DIR" . ,dir))
    ) ;process-spawn
  ) ;define
  (let ((a (spawn "waiter-a")) (b (spawn "waiter-b")))
    (dynamic-wind (lambda () #f)
      (lambda ()
        (let loop
          ((n 300))
          (cond
           ((and (path-exists? (path-join dir "waiter-a"))
              (path-exists? (path-join dir "waiter-b"))
            ) ;and
            (path-write-text (path-join dir "go") "1")
           ) ;
           ((zero? n) (error "waiters did not start"))
           (else (sleep 0.05) (loop (- n 1)))
          ) ;cond
        ) ;let
        (check (process-wait a 10000) => 0)
        (check (process-wait b 10000) => 0)
      ) ;lambda
      (lambda () (stop-child a) (stop-child b))
    ) ;dynamic-wind
  ) ;let
) ;define

(define (refresh-scenario scenario)
  (with-temp-dir
    (lambda (dir)
      (with-site dir
        (lambda (site)
          (define notices 0)
          (define (updated d msg)
            (check d => dir)
            (check-false (path-exists? (path-join dir ".oauth-refresh-lock")))
            (set! notices (+ notices 1))
          ) ;define
          (define (count-file name)
            (let ((p (path-join dir name)))
              (if (path-exists? p) (path-read-text p) "0")
            ) ;let
          ) ;define
          (path-mkdir (path-join dir "models"))
          (path-write-text (path-join dir "models/gfcode-go-cn.json")
            (json->string `(("baseUrl" . ,site)))
          ) ;path-write-text
          (pi-save-auth-oauth! "gfcode-go-cn" "expired" "fixture-refresh" 1 site dir)
          (let* ((cfg
                   (pi-sync-oauth-refresh-hook `((provider . "gfcode-go-cn")
                                                 (config-dir . ,dir)
                                                 (catalog-updated . ,updated))
                   ) ;pi-sync-oauth-refresh-hook
                 ) ;cfg
                 (key (pi-cfg-ref cfg 'request-oauth-key))
                ) ;
            (check-true (%catalog-ready? dir "gfcode-go-cn" 'oauth))
            (check (count-file "count") => "0")
            (cond
             ((equal? scenario "force")
              (check ((pi-cfg-ref cfg 'refresh-oauth-key) cfg "expired")
                =>
                "fixture-access-1"
              ) ;check
              (check (count-file "count") => "1")
              (check (count-file "catalog-count") => "1")
             ) ;
             ((equal? scenario "waiters")
              (concurrent-requests dir)
              (check (key cfg) => "fixture-access-1")
              (check (count-file "count") => "1")
              (check (count-file "catalog-count") => "1")
             ) ;
             ((equal? scenario "catalog")
              (pi-sync-model-catalog! dir cfg)
              (check (count-file "catalog-count") => "1")
              (check-catalog-format (path-join dir "models/gfcode-go-cn/fixture/id.json")
                (lambda () (pi-sync-model-catalog! dir cfg))
                "off"
              ) ;check-catalog-format
             ) ;
             ((equal? scenario "unauthorized")
              (path-write-text (path-join dir "scenario") scenario)
              (check (key cfg) => "fixture-access-2")
              (check (key cfg) => "fixture-access-2")
              (check (count-file "count") => "2")
              (check (count-file "catalog-count") => "2")
             ) ;
             (else (path-write-text (path-join dir scenario) "1")
               (check-false (catch #t (lambda () (key cfg)) (lambda args #f)))
               (check (count-file "count") => (if (equal? scenario "block-save") "1" "0"))
               (check (count-file "catalog-count") => "0")
             ) ;else
            ) ;cond
            (check notices => (if (member scenario '("unauthorized" "force")) 1 0))
          ) ;let*
        ) ;lambda
      ) ;with-site
    ) ;lambda
  ) ;with-temp-dir
) ;define
(for-each refresh-scenario
  '("force" "waiters" "catalog" "unauthorized" "reject-refresh" "block-save")
) ;for-each

(check-report)
