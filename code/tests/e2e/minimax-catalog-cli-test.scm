;; minimax-catalog-cli
;; 同步后在独立 CLI 进程验证原始 ID、本地规格与 Anthropic 协议路由。
;; 语法
;; ----
;; gf test code/tests/e2e/minimax-catalog-cli-test.scm
;; 参数
;; ----
;; 无；假 Key、隔离 HOME 和回环服务。
;; 返回值
;; ----
;; 推理应返回 PONG，失败时报告对应路由；同步不得访问远端列表端点。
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
      (path->string (path-join test-root "code/tests/stub_minimax_endpoint_server.py")
      ) ;path->string
    ) ;define
    (define server (process-spawn (list "python3" stub log) :stdout 'pipe))
    (define host
      (string-append "http://127.0.0.1:"
        (string-trim-both (substring (process-read-line server) 5))
        "/anthropic"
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
                  ("MINIMAX_CN_API_KEY" . "")
                  ("MINIMAX_API_KEY" . "")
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
    (define (infer id effort?)
      (check-true (string-contains? (run (list "--list-models" id)) id))
      (check-true (string-contains? (run (list "--no-session" "--provider"
                                           "minimax-cn" "--model" id
                                           "--thinking" "high" "--print" "Ping"
                                         ) ;list
                                    ) ;run
                    "PONG"
                  ) ;string-contains?
      ) ;check-true
      (let ((record (string->json (path-read-text log))))
        (check (json-ref record 0) => "/anthropic/v1/messages")
        (check (json-ref record 1) => id)
        (check (json-ref record 3) => #t)
        (when effort?
          (check (json-ref record 4) => "high")
          (check-false (json-ref record 5))
          (check (json-ref record 6) => 4096)
        ) ;when
      ) ;let
    ) ;define
    (define (fetch! body)
      (parameterize
        ((%minimax-http (lambda args (cons 200 body))))
        (%sync-provider! dir '() "minimax-cn" 'api-key)
      ) ;parameterize
    ) ;define
    (dynamic-wind (lambda () #f)
      (lambda ()
        (path-mkdir (path-join dir "models/minimax-cn") :parents #t)
        (path-write-text (path-join dir "auth.json")
          "{\"minimax-cn\":{\"type\":\"api_key\",\"key\":\"fixture-access\"}}"
        ) ;path-write-text
        (path-write-text (path-join dir "models/providers.json") "[\"minimax-cn\"]")
        ;; 本地模型文件维护规格与端点覆盖。
        (path-write-text (path-join dir "models/minimax-cn/MiniMax-M3.json")
          (json->string `(("baseUrl" . ,host)
                          ("contextWindow" . 1048576)
                          ("maxTokens" . 512000))
          ) ;json->string
        ) ;path-write-text
        (fetch! "{\"data\":[{\"id\":\"MiniMax-M3\",\"display_name\":\"MiniMax M3\",\"type\":\"model\",\"baseUrl\":\"bad\"},{\"id\":\"MiniMax-M4\",\"type\":\"model\"}],\"has_more\":false}"
        ) ;fetch!
        (infer "MiniMax-M3" #f)
        ;; 未提供本地规格的新模型走 provider 默认端点，不在本用例推理
        (check-true (string-contains? (run '("--provider"
                                             "minimax-cn"
                                             "--list-models"))
                      "MiniMax-M4"
                    ) ;string-contains?
        ) ;check-true
        ;; 通过真实 CLI 请求核对两个同步模型均只发送 effort。
        (for-each
          (lambda (id)
            (path-write-text (path-join dir "models/minimax-cn" (string-append id ".json"))
              (json->string `(("id" . ,id)
                              ("baseUrl" . ,host)
                              ("maxTokens" . 4096)))
            ) ;path-write-text
          ) ;lambda
          '("MiniMax-M3.1-Flash" "MiniMax-M4")
        ) ;for-each
        (fetch! "{\"data\":[{\"id\":\"MiniMax-M3\",\"type\":\"model\"},{\"id\":\"MiniMax-M3.1-Flash\",\"type\":\"model\"},{\"id\":\"MiniMax-M4\",\"type\":\"model\"}]}"
        ) ;fetch!
        (infer "MiniMax-M3.1-Flash" #t)
        (infer "MiniMax-M4" #t)
        (fetch! "{\"data\":[],\"has_more\":false}")
        (check-false (string-contains? (run '("--provider"
                                              "minimax-cn"
                                              "--list-models"))
                       "MiniMax-M3"
                     ) ;string-contains?
        ) ;check-false
        (check-false (path-exists? (path-join dir "models/minimax-cn/MiniMax-M3.json")))
        (check-false (file-exists? (string-append log ".gets")))
      ) ;lambda
      (lambda () (stop-child server))
    ) ;dynamic-wind
  ) ;lambda
) ;with-temp-dir

(check-report)
