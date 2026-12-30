;; deepseek-catalog-cli
;; 同步后在独立 CLI 进程验证原始 ID、本地协议、地址与 User-Agent。
;; 语法
;; ----
;; gf test code/tests/e2e/deepseek-catalog-cli-test.scm
;; 参数
;; ----
;; 无；假 Key、隔离 HOME 和回环服务。
;; 返回值
;; ----
;; 两次推理均应返回 PONG，且请求 User-Agent 为 gfcode 加仓库版本号，失败时报告对应路由。
(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii string)
  (liii subprocess)
  (liii list)
  (scheme process-context)
  (liii tempfile)
  (liii pi code config model-catalog-sync)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (dir)
    (define log (path->string (path-join dir "requests")))
    (define stub
      (path->string (path-join test-root "code/tests/stub_gfcode_endpoint_server.py"))
    ) ;define
    (define server (process-spawn (list "python3" stub log) :stdout 'pipe))
    (define host
      (string-append "http://127.0.0.1:"
        (string-trim-both (substring (process-read-line server) 5))
        "/team/gfcode/v1"
      ) ;string-append
    ) ;define
    (define overrides
      `(("HOME" . ,dir)
        ("USERPROFILE" . ,dir)
        ("GF_CONFIG_DIR" . ,dir)
        ("PI_CODING_AGENT_DIR" . ,dir)
        ("DEEPSEEK_API_KEY" . "")
        ("HTTPS_PROXY" . "http://127.0.0.1:1")
        ("NO_PROXY" . "127.0.0.1"))
    ) ;define
    (define child-env
      (append overrides
        (filter
          (lambda (kv) (not (member (car kv) (map car overrides))))
          (get-environment-variables)
        ) ;filter
      ) ;append
    ) ;define
    (define (run args)
      (let ((p
              (process-spawn (append (list (executable) "pi") args)
                :cwd    test-root
                :env    child-env
                :stdout 'pipe
                :stderr 'stdout
              ) ;process-spawn
            ) ;p
           ) ;
        (dynamic-wind (lambda () #f)
          (lambda ()
            (let loop
              ((s ""))
              (let ((v (process-read p)))
                (if (eof-object? v)
                  (begin
                    (let ((rc (process-wait p 30000)))
                      (check rc => 0)
                      s
                    ) ;let
                  ) ;begin
                  (loop (string-append s v))
                ) ;if
              ) ;let
            ) ;let
          ) ;lambda
          (lambda () (stop-child p))
        ) ;dynamic-wind
      ) ;let
    ) ;define
    (define (infer id endpoint)
      (check-true (string-contains? (run (list "--list-models" id)) id))
      (check-true (string-contains? (run (list "--no-session" "--provider" "deepseek" "--model" id "--print" "Ping")
                                    ) ;run
                    "PONG"
                  ) ;string-contains?
      ) ;check-true
      (let ((record (string->json (path-read-text log))))
        (check (json-ref record 0) => (string-append "/team/gfcode/v1/" endpoint))
        (check (json-ref record 1) => id)
        (check (json-ref record 6)
          =>
          (string-append "gfcode/"
            (json-ref-string
              (json-ref (string->json (path-read-text (path-join test-root "gfproject.json")))
                "package"
              ) ;json-ref
              "version"
              ""
            ) ;json-ref-string
          ) ;string-append
        ) ;check
      ) ;let
    ) ;define
    (define (fetch! body)
      (parameterize
        ((%deepseek-http (lambda args (cons 200 body))))
        (%sync-provider! dir '() "deepseek" 'api-key)
      ) ;parameterize
    ) ;define
    (dynamic-wind (lambda () #f)
      (lambda ()
        (path-mkdir (path-join dir "models/deepseek") :parents #t)
        (path-write-text (path-join dir "auth.json")
          "{\"deepseek\":{\"type\":\"api_key\",\"key\":\"fixture-access\"}}"
        ) ;path-write-text
        (path-write-text (path-join dir "models/providers.json") "[\"deepseek\"]")
        (path-write-text (path-join dir "models/deepseek/manual.json")
          "{\"id\":\"team/new\"}"
        ) ;path-write-text
        (fetch! "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"deepseek-flash\",\"owned_by\":\"ds\",\"baseUrl\":\"bad\"},{\"object\":\"model\",\"id\":\"team/new\",\"owned_by\":\"ds\",\"api\":\"bad\"}]}"
        ) ;fetch!
        (for-each
          (lambda (name api)
            (let* ((file (path-join dir "models/deepseek" name))
                   (model (string->json (path-read-text file)))
                  ) ;
              (path-write-text file
                (json->string `(("baseUrl" . ,host) ("api" . ,api) ,@model))
              ) ;path-write-text
            ) ;let*
          ) ;lambda
          '("deepseek-flash.json" "manual.json")
          '("openai-completions" "openai-responses")
        ) ;for-each
        (infer "deepseek-flash" "chat/completions")
        (infer "team/new" "responses")
        (fetch! "{\"object\":\"list\",\"data\":[]}")
        (check-false (string-contains? (run '("--provider"
                                              "deepseek"
                                              "--list-models"))
                       "deepseek-v4-pro"
                     ) ;string-contains?
        ) ;check-false
        (check-false (path-exists? (path-join dir "models/deepseek/deepseek-v4-pro.json"))
        ) ;check-false
        (check-false (file-exists? (string-append log ".gets")))
      ) ;lambda
      (lambda () (stop-child server))
    ) ;dynamic-wind
  ) ;lambda
) ;with-temp-dir

(check-report)
