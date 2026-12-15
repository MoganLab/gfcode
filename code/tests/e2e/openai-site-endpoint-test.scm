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
;; 会员限制只结算一次；未确认的网关响应保留既有恢复机会。
(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii subprocess)
  (liii tempfile)
  (liii pi ai auth)
  (liii pi ai auth oauth store)
  (liii pi ai config credential)
  (liii pi ai abort)
  (liii go)
  (liii time)
  (only (liii pi code modes output) handle-print-result)
  (liii pi ai dispatch)
  (liii pi ai message)
  (liii pi ai config runtime)
  (liii pi ai config model-metadata)
  (liii pi code config model-catalog-sync)
  (liii pi code cli args)
  (liii pi code event)
  (liii string)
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
  (let ((msgs (list (pi-user-message "ping"))) (provider (pi-cfg-ref cfg 'provider)))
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

(define (verify-print resp text)
  (let ((out (open-output-string)) (saved *stderr*) (status #f))
    (define stdout
      (with-output-to-string
        (lambda ()
          (dynamic-wind (lambda () (set! *stderr* out))
            (lambda () (set! status (handle-print-result resp)))
            (lambda () (set! *stderr* saved))
          ) ;dynamic-wind
        ) ;lambda
      ) ;with-output-to-string
    ) ;define
    (check status => 1)
    (check stdout => "")
    (check (get-output-string out) => (string-append text "\n"))
  ) ;let
) ;define

(define (verify-output resp text id api)
  (verify-print resp text)
  (check (pi-assistant-message-content resp) => '())
  (check (pi-assistant-message-error-message resp) => text)
  (check (pi-assistant-message-provider resp) => provider)
  (check (pi-assistant-message-model resp) => id)
  (check (pi-assistant-message-api resp) => api)
  (let* ((event (pi-event->json (pi-build-json-event 'message_end (list resp))))
         (msg (json-ref event "message"))
        ) ;
    (check (json-ref event "type") => "message_end")
    (check (json-ref msg "stopReason") => "error")
    (check (json-ref msg "errorMessage") => text)
  ) ;let*
) ;define

(define (verify-rejection cfg id api log stream?)
  (define rotations 0)
  (define refreshes 0)
  (define (rotate . args)
    (set! rotations (+ rotations 1))
    'exhausted
  ) ;define
  (define (refresh . args)
    (set! refreshes (+ refreshes 1))
    #f
  ) ;define
  (define current
    (pi-cfg-set (pi-cfg-set cfg 'rotate-key rotate) 'refresh-oauth-key refresh)
  ) ;define
  (define trace (string-append log ".trace"))
  (define (run name expected requests rotated refreshed)
    (set! rotations 0)
    (set! refreshes 0)
    (path-write-text (string-append log ".case") name)
    (path-write-text trace "")
    (let ((resp (request current stream?)))
      (check (pi-assistant-message-stop-reason resp) => "error")
      (check (list name (path-read-text trace) rotations refreshes)
        =>
        (list name requests rotated refreshed)
      ) ;check
      (cond (expected (verify-output resp expected id api))
            ((equal? requests "PG")
             (check-true (string-contains? (pi-assistant-message-error-message resp)
                           "token invalid or quota exceeded"
                         ) ;string-contains?
             ) ;check-true
            ) ;
      ) ;cond
    ) ;let
  ) ;define
  (run "direct" "直接提示" "P" 0 0)
  (run "missing" "配置 A" "PG" 0 0)
  (run "missing-fail" "该功能需开通会员后使用" "PG" 0 0)
  (run "gateway401" "配置 A" "PG" 0 0)
  (run "A" "配置 A" "PG" 0 0)
  (run "B" "配置 B" "PG" 0 0)
  (for-each (lambda (name) (run name #f "PG" 1 0))
    '("401" "403" "404" "invalid" "failed" "empty" "large" "redirect" "timeout")
  ) ;for-each
  (for-each (lambda (name) (run name #f "P" 1 0)) '("daily" "ordinary" "rate"))
  (run "expired" #f "P" 0 (if (equal? api "openai-completions") 1 0))
) ;define

;; 等回环服务记录 GET 后再发出取消信号。

(define (cancel-on-get ch trace)
  (let loop
    ((left 300))
    (cond ((equal? (path-read-text trace) "PG") (chan-send! ch 'abort 0))
          ((positive? left) (sleep 0.01) (loop (- left 1)))
    ) ;cond
  ) ;let
) ;define

(define (verify-stream cfg log)
  (define trace (string-append log ".trace"))
  (define (select! name)
    (path-write-text (string-append log ".case") name)
    (path-write-text trace "")
  ) ;define
  (for-each
    (lambda (name)
      (select! name)
      (let ((blocks (pi-assistant-message-content (request cfg #t))))
        (check (path-read-text trace) => "P")
        (check (length blocks) => 1)
        (if (equal? name "tool")
          (check-true (pi-tool-call-block? (car blocks)))
          (check (pi-text-block-text (car blocks)) => "部分")
        ) ;if
      ) ;let
    ) ;lambda
    '("partial" "tool")
  ) ;for-each
  (select! "cancel")
  (let ((ch (make-chan 1)))
    (dynamic-wind (lambda () (pi-abort-arm-chan! ch))
      (lambda ()
        (go (cancel-on-get ch trace))
        (check (pi-assistant-message-stop-reason (request cfg #t)) => "aborted")
        (check (path-read-text trace) => "PG")
      ) ;lambda
      (lambda () (pi-abort-reset!))
    ) ;dynamic-wind
  ) ;let
) ;define

(define (verify-refresh cfg site log stream?)
  (define store (pi-cfg-ref cfg 'oauth-store))
  (define (refresh config key)
    (pi-oauth-store-set! store
      (pi-credential provider #f "oauth" "fixture-next" "fixture-refresh"
        9999999999999 site
      ) ;pi-credential
    ) ;pi-oauth-store-set!
    "fixture-next"
  ) ;define
  (path-write-text (string-append log ".case") "refresh")
  (path-write-text (string-append log ".trace") "")
  (let ((resp (request (pi-cfg-set cfg 'refresh-oauth-key refresh) stream?)))
    (check (path-read-text (string-append log ".trace")) => "PPG")
    (check (pi-assistant-message-error-message resp) => "配置 A")
  ) ;let
) ;define

(define (verify-other-provider site id api log)
  (let ((cfg (pi-make-request-config "other"
               id
               "fixture-other"
               :base-url     (string-append site "/gfcode")
               :provider-api api
             ) ;pi-make-request-config
        ) ;cfg
       ) ;
    (path-write-text (string-append log ".case") "missing")
    (for-each
      (lambda (stream?)
        (path-write-text (string-append log ".trace") "")
        (let ((resp (request cfg stream?)))
          (check (path-read-text (string-append log ".trace")) => "P")
          (check (pi-assistant-message-provider resp) => "other")
          (check-false (equal? (pi-assistant-message-error-message resp)
                         "该功能需开通会员后使用"
                       ) ;equal?
          ) ;check-false
        ) ;let
      ) ;lambda
      '(#f #t)
    ) ;for-each
  ) ;let
) ;define

(define (verify-membership dir site log id api)
  (let* ((headers '(("x-test" . "inference-only")))
         (cfg (pi-cfg-set (reload dir site id) 'headers headers))
        ) ;
    (for-each (lambda (stream?) (verify-rejection cfg id api log stream?))
      (list #f #t)
    ) ;for-each
    (verify-stream cfg log)
    (verify-other-provider site id api log)
    (when (equal? api "openai-completions")
      (for-each (lambda (stream?) (verify-refresh (reload dir site id) site log stream?))
        '(#f #t)
      ) ;for-each
    ) ;when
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
          (check (path-read-text (string-append log ".gets"))
            =>
            "/team/api/v1/oauth2/gfcode_models\n"
          ) ;check
          (verify-membership dir site log "gateway/v2/model:fast" "openai-completions")
          (verify-membership dir site log "team%2Fmodel-v2" "openai-responses")
          (with-server other (lambda (new-site) (verify-switch dir new-site other)))
        ) ;lambda
      ) ;with-server
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
