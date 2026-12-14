;; openai-site-endpoint
;; 在回环站点上验证模型目录同步后的推理端点。
;; 语法
;; ----
;; gf test code/tests/e2e/openai-site-endpoint-test.scm
;; 参数
;; ----
;; 无；使用临时配置目录和两个回环站点。
;; 返回值
;; ----
;; 同步后的模型通过两种协议发出普通及流式请求；换站不复用旧凭据。
(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii subprocess)
  (liii tempfile)
  (liii pi ai auth)
  (liii pi ai dispatch)
  (liii pi ai message)
  (liii pi ai config runtime)
  (liii pi ai config model-metadata)
  (liii pi code config model-catalog-sync)
  (liii pi code cli args)
  (only (liii pi code config) resolve-pi-config)
) ;import
(check-set-mode! 'report-failed)

(define provider "gfcode-go-cn")

(define stub
  (if (file-exists? "tests/stub_gfcode_endpoint_server.py")
    "tests/stub_gfcode_endpoint_server.py"
    "code/tests/stub_gfcode_endpoint_server.py"
  ) ;if
) ;define

(define (with-server log run)
  (let ((p (process-spawn (list "python3" stub log) :stdout 'pipe)))
    (dynamic-wind (lambda () #f)
      (lambda ()
        (let ((line (process-read-line p)))
          (run (string-append "http://127.0.0.1:" (substring line 5) "/team"))
        ) ;let
      ) ;lambda
      (lambda () (process-kill p) (process-wait p 2000) (process-close p))
    ) ;dynamic-wind
  ) ;let
) ;define

(define (set-site! dir site)
  (path-write-text (path-join dir "models/gfcode-go-cn.json")
    (json->string `(("baseUrl" . ,(string-append site "/"))))
  ) ;path-write-text
) ;define

(define (reload dir site id)
  (let ((cfg (resolve-pi-config (parse-pi-args (list "--provider" provider "--model" id))
               (list (cons "PI_CODING_AGENT_DIR" dir))
             ) ;resolve-pi-config
        ) ;cfg
       ) ;
    ;; Never dispatch to a fallback host, even when endpoint resolution regresses.
    (unless (equal? (pi-model-metadata-base-url (pi-cfg-ref cfg 'model-meta))
              (string-append site "/gfcode")
            ) ;equal?
      (error "unexpected non-fixture base URL")
    ) ;unless
    cfg
  ) ;let
) ;define

(define (request cfg stream?)
  (let ((msgs (list (pi-user-message "ping"))))
    (if stream?
      (pi-request-provider-stream provider cfg msgs #f '() #f 5)
      (pi-request-provider provider cfg msgs #f '() 5)
    ) ;if
  ) ;let
) ;define

(define (verify-requests cfg target id encoded log)
  (for-each
    (lambda (stream?)
      (let ((resp (request cfg stream?)))
        (check (pi-assistant-message-stop-reason resp) => "stop")
        (check (pi-text-block-text (car (pi-assistant-message-content resp))) => "PONG")
        (check (string->json (path-read-text log))
          =>
          (vector target id (if stream? 'true 'false) 'true (vector encoded) "preserved")
        ) ;check
      ) ;let
    ) ;lambda
    '(#f #t)
  ) ;for-each
) ;define

(define (verify-model dir site id stem encoded route log)
  (let* ((file (path-join dir (string-append "models/gfcode-go-cn/" stem ".json")))
         (headers '(("Model" . "old")
                    ("model" . "older")
                    ("x-test" . "preserved")))
         (settings '((headers ("MODEL" . "ignored"))
                     (retry (enabled . #t)
                       (max-retries . 1)
                       (base-delay-ms . 10)))
         ) ;settings
         (cfg (pi-cfg-set (pi-cfg-set (reload dir site id) 'headers headers)
                'settings
                settings
              ) ;pi-cfg-set
         ) ;cfg
         (model (string->json (path-read-text file)))
         (target (string-append "/team/gfcode/v1/" route))
         (url (string-append site "/gfcode?model=old&lane=test&model=older"))
         (with-query (pi-cfg-set cfg 'model-meta (pi-model-metadata id id provider url 4096 128))
         ) ;with-query
        ) ;
    (check-false (json-contains-key? model "baseUrl"))
    (check (json-ref model "id") => id)
    (verify-requests cfg target id encoded log)
    (verify-requests with-query (string-append target "?lane=test") id encoded log)
  ) ;let*
) ;define

(define (verify-switch dir site log)
  (set-site! dir site)
  (request (reload dir site "gateway/v2/model:fast") #f)
  (when (file-exists? log)
    (check (vector-ref (string->json (path-read-text log)) 3) => 'false)
  ) ;when
) ;define
(with-temp-dir
  (lambda (dir)
    (let ((log (path->string (path-join dir "requests")))
          (other (path->string (path-join dir "other")))
         ) ;
      (path-mkdir (path-join dir "models"))
      (with-server log
        (lambda (site)
          (set-site! dir site)
          (pi-save-auth-oauth! provider "fixture-access" "fixture-refresh"
            9999999999999 site dir
          ) ;pi-save-auth-oauth!
          (check (pi-sync-model-catalog! dir '())
            =>
            '((completed "gateway/v2/model:fast" "team%2Fmodel-v2")
              (failed . #f))
          ) ;check
          (check (path-read-text (string-append log ".gets"))
            =>
            "/team/api/v1/oauth2/gfcode_models\n"
          ) ;check
          (verify-model dir site "gateway/v2/model:fast"
            "gateway/v2/model%3Afast" "gateway%2Fv2%2Fmodel%3Afast"
            "chat/completions" log
          ) ;verify-model
          (check (string->json (path-read-text (string-append log ".retry")))
            =>
            #("/team/gfcode/v1/chat/completions?lane=test"
              "gateway/v2/model:fast"
              false
              true
              #("gateway%2Fv2%2Fmodel%3Afast")
              "preserved"
            ) ;#
          ) ;check
          (verify-model dir site "team%2Fmodel-v2" "team%252Fmodel-v2"
            "team%252Fmodel-v2" "responses" log
          ) ;verify-model
          (with-server other (lambda (new-site) (verify-switch dir new-site other)))
        ) ;lambda
      ) ;with-server
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
