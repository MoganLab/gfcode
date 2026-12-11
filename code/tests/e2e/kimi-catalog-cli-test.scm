;; kimi-catalog-cli
;; 隔离目录同步后启动独立 CLI，读取模型列表并向回环站点发送原始模型 ID。
;; 语法
;; ----
;; gf test code/tests/e2e/kimi-catalog-cli-test.scm
;; 参数
;; ----
;; 无；使用临时 HOME、假 Key 与本地 HTTP 服务。
;; 返回值
;; ----
;; 模型列表含同步项，推理请求使用相同 ID 且只发给回环服务器。
(import (scheme base)
  (liii json)
  (liii path)
  (liii check)
  (liii string)
  (liii subprocess)
  (liii tempfile)
  (liii pi code config model-catalog-sync)
  (liii pi code config models-http-list kimi-coding)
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
      (if (file-exists? "tests/stub_gfcode_endpoint_server.py")
        "tests/stub_gfcode_endpoint_server.py"
        "code/tests/stub_gfcode_endpoint_server.py"
      ) ;if
    ) ;define
    (define proc (process-spawn (list "python3" stub log) :stdout 'pipe))
    (define host
      (string-append "http://127.0.0.1:"
        (string-trim-both (substring (process-read-line proc) 5))
        "/team/gfcode/v1"
      ) ;string-append
    ) ;define
    (define (run args)
      (let ((p
              (process-spawn (append (list (executable) "pi") args)
                :cwd test-root
                :env
                `(("HOME" . ,dir)
                  ("GF_CONFIG_DIR" . ,dir)
                  ("PI_CODING_AGENT_DIR" . ,dir)
                  ("KIMI_API_KEY" . "")
                  ("HTTPS_PROXY" . "http://127.0.0.1:1")
                  ("NO_PROXY" . "127.0.0.1"))
                :stdout 'pipe
                :stderr 'stdout
              ) ;process-spawn
            ) ;p
           ) ;
        (dynamic-wind (lambda () #f)
          (lambda ()
            (check (process-wait p 30000) => 0)
            (let loop
              ((s ""))
              (let ((v (process-read p)))
                (if (eof-object? v) s (loop (string-append s v)))
              ) ;let
            ) ;let
          ) ;lambda
          (lambda () (stop-child p))
        ) ;dynamic-wind
      ) ;let
    ) ;define
    (dynamic-wind (lambda () #f)
      (lambda ()
        (path-mkdir (path-join dir "models"))
        (path-write-text (path-join dir "auth.json")
          "{\"kimi-coding\":{\"type\":\"api_key\",\"key\":\"fixture-access\"}}"
        ) ;path-write-text
        (path-write-text (path-join dir "models/providers.json") "[\"kimi-coding\"]")
        (path-write-text (path-join dir "models/kimi-coding.json")
          (json->string `(("baseUrl" . ,host)))
        ) ;path-write-text
        (parameterize
          ((%kimi-http (lambda args
                         (cons 200 "{\"data\":[{\"id\":\"team/opaque\",\"limit\":{\"context\":8192}}]}")
                       ) ;lambda
           ) ;%kimi-http
          ) ;
          (%sync-provider! dir '() "kimi-coding" 'api-key)
        ) ;parameterize
        (check-true (string-contains? (run '("--list-models" "team/opaque")) "team/opaque")
        ) ;check-true
        (check-true (string-contains? (run '("--no-session" "--provider"
                                             "kimi-coding" "--model"
                                             "team/opaque" "--print" "Ping")
                                      ) ;run
                      "PONG"
                    ) ;string-contains?
        ) ;check-true
        (check (json-ref (string->json (path-read-text log)) 1) => "team/opaque")
      ) ;lambda
      (lambda () (stop-child proc))
    ) ;dynamic-wind
  ) ;lambda
) ;with-temp-dir

(check-report)
