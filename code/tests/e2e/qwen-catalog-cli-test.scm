;; qwen-catalog-cli
;; 同步后在独立 CLI 进程验证原始 ID、本地协议与地址。
;; 语法
;; ----
;; gf test code/tests/e2e/qwen-catalog-cli-test.scm
;; 参数
;; ----
;; 无；假 Key、隔离 HOME 和回环服务。
;; 返回值
;; ----
;; 两次推理均应返回 PONG，失败时报告对应路由。
(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii string)
  (liii subprocess)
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
    (define (run args)
      (let ((p
              (process-spawn (append (list (executable) "pi") args)
                :cwd test-root
                :env
                `(("HOME" . ,dir)
                  ("GF_CONFIG_DIR" . ,dir)
                  ("PI_CODING_AGENT_DIR" . ,dir)
                  ("QWEN_TOKEN_PLAN_TEAM_CN_API_KEY" . "")
                  ("QWEN_TOKEN_PLAN_CN_API_KEY" . "")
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
    (define (infer id endpoint)
      (check-true (string-contains? (run (list "--list-models" id)) id))
      (check-true (string-contains? (run (list "--no-session" "--provider"
                                           "qwen-token-plan-cn" "--model" id
                                           "--print" "Ping"
                                         ) ;list
                                    ) ;run
                    "PONG"
                  ) ;string-contains?
      ) ;check-true
      (let ((record (string->json (path-read-text log))))
        (check (json-ref record 0) => (string-append "/team/gfcode/v1/" endpoint))
        (check (json-ref record 1) => id)
      ) ;let
    ) ;define
    (define (fetch! body)
      (parameterize
        ((%qwen-http (lambda args (cons 200 body))))
        (%sync-provider! dir '() "qwen-token-plan-cn" 'api-key)
      ) ;parameterize
    ) ;define
    (dynamic-wind (lambda () #f)
      (lambda ()
        (path-mkdir (path-join dir "models/qwen-token-plan-cn") :parents #t)
        (path-write-text (path-join dir "auth.json")
          "{\"qwen-token-plan-cn\":{\"type\":\"api_key\",\"key\":\"fixture-access\"}}"
        ) ;path-write-text
        (path-write-text (path-join dir "models/providers.json")
          "[\"qwen-token-plan-cn\"]"
        ) ;path-write-text
        (path-write-text (path-join dir "models/qwen-token-plan-cn/manual.json")
          "{\"id\":\"team/new\"}"
        ) ;path-write-text
        (fetch! "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"qwen3.8-max\",\"owned_by\":\"system\",\"baseUrl\":\"bad\"},{\"object\":\"model\",\"id\":\"team/new\",\"owned_by\":\"system\",\"api\":\"bad\"}]}"
        ) ;fetch!
        ;; 同步后替换模型路由，确保 CLI 只访问回环服务。
        (for-each
          (lambda (name api)
            (let* ((file (path-join dir "models/qwen-token-plan-cn" name))
                   (model (string->json (path-read-text file)))
                  ) ;
              (path-write-text file
                (json->string (json-set (json-set model "baseUrl" host) "api" api))
              ) ;path-write-text
            ) ;let*
          ) ;lambda
          '("qwen3.8-max.json" "manual.json")
          '("openai-completions" "openai-responses")
        ) ;for-each
        (infer "qwen3.8-max" "chat/completions")
        (infer "team/new" "responses")
        (fetch! "{\"object\":\"list\",\"data\":[]}")
        (check-false (string-contains? (run '("--provider"
                                              "qwen-token-plan-cn"
                                              "--list-models"))
                       "qwen3.8-flash"
                     ) ;string-contains?
        ) ;check-false
        (check-false (path-exists? (path-join dir "models/qwen-token-plan-cn/qwen3.8-flash.json"))
        ) ;check-false
        (check-false (file-exists? (string-append log ".gets")))
      ) ;lambda
      (lambda () (stop-child server))
    ) ;dynamic-wind
  ) ;lambda
) ;with-temp-dir

(check-report)
