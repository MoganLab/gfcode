;; pi-probe-node
;; 在进程内使用非流式请求向候选节点发送微型 ping 预检。
;;
;; 语法
;; ----
;; (pi-probe-node node [timeout-ms config-dir request-fn opt-retry])
;;
;; 参数
;; ----
;; node : <chain-node>
;; 待探测节点。
;; timeout-ms : number (可选)
;; 请求超时毫秒数。
;; config-dir : (or string path #f) (可选)
;; 隔离配置目录，同时用于按天日志。
;; request-fn : procedure (可选)
;; 测试用请求函数，接收 (provider config msgs sys-prompt tools timeout retry)，
;; 返回 <pi-assistant-message>。
;; opt-retry : alist | #f (可选)
;; 重试配置覆盖；缺省为 #f（遵循 gf pi 已有的重试机制，默认重试 3 次，429 耗尽才判不可用）。
;;
;; 返回值
;; ----
;; boolean
;; 响应未标记 error/aborted 时返回 #t（max_tokens 截断导致正文为空也算健康）；
;; 失败时记录一条 FAIL 日志并返回 #f。
;;
;; 说明
;; ----
;; 节点配置解析（含模型未启用）在 %probe-node-config 进行；解析抛 pi-config-error
;; 时由本函数的外层 catch 收敛为 config-error 分类并记 [FAIL]，保留原始
;; "Model ... is not available for provider ..." 原因后返回 #f，不构造空 baseUrl
;; 兜底配置，也不进入探活请求桩。

(import (scheme base)
  (scheme file)
  (scheme process-context)
  (liii check)
  (liii pi code config)
  (liii os)
  (liii path)
  (liii shutil)
  (liii string)
  (liii pi ai message)
  (liii pi ai config model-metadata)
  (liii pi code config)
  (liii pi code cli args)
  (liii pi code all-in-one probe)
  (liii pi code all-in-one alarm)
  (liii pi code all-in-one types)
) ;import

(check-set-mode! 'report-failed)

(define TMP-DIR
  (path->string
    (path-join (path-temp-dir)
      (string-append "aio-probe-test-" (number->string (getpid)))
    ) ;path-join
  ) ;path->string
) ;define

(define NODE (make-chain-node "kimi1" "kimi-k3" "high"))

(when (file-exists? TMP-DIR)
  (rmtree TMP-DIR #t)
) ;when
(path-mkdir (path TMP-DIR) :parents #t :exist-ok #t)
;; gprov 夹具：plain 在 gprov 的 models 白名单内，模型文件声明自定义认证头
;; x-goog-api-key: ${API_KEY}，用于验证链节点探活获得与真实请求一致的节点
;; headers 透传。other 不在白名单内，用于反向对照普通 resolve-pi-config。
;; kimi1 夹具：kimi-k3 在 kimi1 的 models 白名单内并带可解析的模型文件，
;; 使探活能真实走 resolve-pi-config（修复 %probe-node-config 不再用兜底配置
;; 吞掉配置异常后，未完整配置的节点会探活失败，因此主路径 NODE 必须可解析）。
(path-mkdir (path (path-join TMP-DIR "models" "gprov"))
  :parents  #t
  :exist-ok #t
) ;path-mkdir
(path-mkdir (path (path-join TMP-DIR "models" "kimi1"))
  :parents  #t
  :exist-ok #t
) ;path-mkdir
(path-write-text (path->string (path-join TMP-DIR "models" "providers.json"))
  "[\"gprov\",\"kimi1\"]"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "auth.json"))
  "{\"gprov\":{\"type\":\"api_key\",\"key\":\"gprov-secret\"},\"kimi1\":{\"type\":\"api_key\",\"key\":\"kimi-secret\"}}"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "gprov.json"))
  "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:2\",\"models\":[\"plain\"]}"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "kimi1.json"))
  "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:3\",\"models\":[\"kimi-k3\"]}"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "gprov" "plain.json"))
  "{\"id\":\"plain\",\"name\":\"plain\",\"headers\":{\"x-goog-api-key\":\"${API_KEY}\"},\"contextWindow\":123456,\"maxTokens\":4096}"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "gprov" "other.json"))
  "{\"id\":\"other\",\"name\":\"other\"}"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "kimi1" "kimi-k3.json"))
  "{\"id\":\"kimi-k3\",\"name\":\"kimi-k3\",\"reasoning\":true,\"thinkingLevelMap\":{\"low\":\"low\",\"high\":\"high\",\"max\":\"max\"},\"contextWindow\":262144}"
) ;path-write-text

(define (reset-log!)
  (let ((file (resolve-alarm-log-path TMP-DIR)))
    (when (file-exists? (path->string file))
      (delete-file (path->string file))
    ) ;when
  ) ;let
) ;define

(define (log-text)
  (path-read-text (path->string (resolve-alarm-log-path TMP-DIR)))
) ;define

(define (check-failure status-msg expected-code expected-text)
  (reset-log!)
  (check-false (pi-probe-node NODE
                 4321
                 TMP-DIR
                 (lambda (provider config msgs sys-prompt tools timeout retry)
                   (pi-assistant-message '() :stop-reason "error" :error-message status-msg)
                 ) ;lambda
               ) ;pi-probe-node
  ) ;check-false
  (let ((content (log-text)))
    (check-true (string-contains? content " [FAIL] provider=kimi1 model=kimi-k3 "))
    (check-true (string-contains? content (string-append "error=" expected-code " "))
    ) ;check-true
    (check-true (string-contains? content expected-text))
  ) ;let
) ;define

;; 1. 成功请求：非流式收集响应，只携带 ping，不带主会话历史
(let ((captured #f))
  (check-true
    (pi-probe-node NODE
      4321
      TMP-DIR
      (lambda (provider config msgs sys-prompt tools timeout retry)
        (set! captured (list provider config msgs sys-prompt tools timeout retry))
        (pi-assistant-message (list (pi-text-block "pong\n")) "stop")
      ) ;lambda
    ) ;pi-probe-node
  ) ;check-true
  (let* ((provider (list-ref captured 0))
         (config (list-ref captured 1))
         (msgs (list-ref captured 2))
         (sys-prompt (list-ref captured 3))
         (tools (list-ref captured 4))
         (timeout (list-ref captured 5))
         (retry (list-ref captured 6))
        ) ;
    (check provider => "kimi1")
    (check (pi-cfg-ref config 'model-id) => "kimi-k3")
    (check (pi-cfg-ref config 'thinking-level) => "high")
    (check (length msgs) => 1)
    (check (pi-user-message-content (car msgs)) => "ping")
    (check sys-prompt => #f)
    (check tools => '())
    (check timeout => (/ 4321 1000))
    (check retry => #f)
  ) ;let*
) ;let

;; 2. 429 重试机制：底层按已有机制重试，若在 3 次内自愈成功，探活判定为可用（#t），不记录 FAIL
(let ((simulated-attempts 0))
  (reset-log!)
  (check-true
    (pi-probe-node NODE
      2000
      TMP-DIR
      (lambda (provider config msgs sys-prompt tools timeout retry)
        ;; 模拟真实底层协议的重试机制：只要没禁用重试，前 2 次 429，第 3 次成功
        (let loop
          ((attempt 1))
          (set! simulated-attempts attempt)
          (if (< attempt 3)
            (loop (+ attempt 1))
            (pi-assistant-message (list (pi-text-block "pong\n")) "stop")
          ) ;if
        ) ;let
      ) ;lambda
    ) ;pi-probe-node
  ) ;check-true
  (check simulated-attempts => 3)
  ;; 成功时不应写入 FAIL 日志
  (check-false (file-exists? (path->string (resolve-alarm-log-path TMP-DIR))))
) ;let

;; 2b. 超时重试机制：底层将超时与 429/0 一同重试，自愈成功则探活可用（#t），不记录 FAIL
(let ((simulated-attempts 0))
  (reset-log!)
  (check-true
    (pi-probe-node NODE
      2000
      TMP-DIR
      (lambda (provider config msgs sys-prompt tools timeout retry)
        (let loop
          ((attempt 1))
          (set! simulated-attempts attempt)
          (if (< attempt 3)
            (loop (+ attempt 1))
            (pi-assistant-message (list (pi-text-block "pong\n")) "stop")
          ) ;if
        ) ;let
      ) ;lambda
    ) ;pi-probe-node
  ) ;check-true
  (check simulated-attempts => 3)
  (check-false (file-exists? (path->string (resolve-alarm-log-path TMP-DIR))))
) ;let

;; 3. 429 达到 3 次重试上限仍未恢复时，判定为不可用（#f），并记录 429 FAIL 日志
(check-failure "HTTP 429 after 3 attempts: rate limit exceeded"
  "429"
  "rate limit"
) ;check-failure

;; 3b. 超时达到重试上限仍未恢复时，判定为不可用（#f），并记录 timeout FAIL 日志
(check-failure "Request timed out after 8s"
  "timeout"
  "Request timed out after 8s"
) ;check-failure

;; 4. 显式传入 opt-retry 时，能正确透传覆盖（如显式禁用重试）
(let ((captured-retry 'unset))
  (pi-probe-node NODE
    1000
    TMP-DIR
    (lambda (p c m s t to retry)
      (set! captured-retry retry)
      (pi-assistant-message (list (pi-text-block "pong")) "stop")
    ) ;lambda
    '((enabled . #f))
  ) ;pi-probe-node
  (check captured-retry => '((enabled . #f)))
) ;let

;; 5. 常见 HTTP 错误一视同仁，返回 #f 并追加对应错误码
(check-failure "Error: HTTP 529 after 3 attempts: overloaded"
  "529"
  "overloaded"
) ;check-failure
(check-failure "HTTP 429: exceeded_current_quota_error" "429" "quota")
(check-failure "HTTP 401: Invalid API Key" "401" "Invalid API Key")
(check-failure "HTTP 402: insufficient balance" "402" "balance")
(check-failure "Request failed: Could not resolve host"
  "network"
  "Could not resolve host"
) ;check-failure
(check-failure "Request failed: connection timed out" "timeout" "timed out")

;; 3. 超时、网络异常与空响应均不会把失败当作健康
(check-failure "probe timeout waiting for response" "timeout" "timeout")
(reset-log!)
(check-false (pi-probe-node NODE
               10
               TMP-DIR
               (lambda args
                 (pi-assistant-message '() :stop-reason "aborted" :error-message "timeout")
               ) ;lambda
             ) ;pi-probe-node
) ;check-false
(check-true (string-contains? (log-text) "error=timeout"))
(check-failure "connection refused" "error" "refused")

;; 截断响应（stop=length、正文为空）仍视为链路健康，
;; 因为探活用极小 max_tokens，不应要求必须输出正文
(reset-log!)
(check-true (pi-probe-node NODE
              1000
              TMP-DIR
              (lambda args (pi-assistant-message '() :stop-reason "length" :error-message #f))
            ) ;pi-probe-node
) ;check-true
(check-false (file-exists? (path->string (resolve-alarm-log-path TMP-DIR))))

;; 4. 请求函数自身抛错也必须收敛为 #f 和一条日志
(reset-log!)
(check-false (pi-probe-node NODE
               1000
               TMP-DIR
               (lambda args (error 'io-error "cannot connect"))
             ) ;pi-probe-node
) ;check-false
(check-true (string-contains? (log-text) "error=exception"))

;; 5. 缺省请求函数在无凭据/隔离目录下安全返回 #f 并记录日志
(reset-log!)
(check-false (pi-probe-node NODE 1000 TMP-DIR))
(check-true (string-contains? (log-text) " [FAIL] provider=kimi1 model=kimi-k3 ")
) ;check-true

;; 6. 链节点探活获得与真实请求相同的节点 headers：gprov/plain 在 gprov 的
;; models 白名单内，模型文件声明 x-goog-api-key: ${API_KEY}；探活解析节点配置后
;; 自定义认证头模板透传到探活请求配置，与真实请求使用同一 %probe-node-config。
(reset-log!)
(let ((hdr-node (make-chain-node "gprov" "plain" "off")) (captured #f))
  (check-true
    (pi-probe-node hdr-node
      1000
      TMP-DIR
      (lambda (provider config msgs sys-prompt tools timeout retry)
        (set! captured (list provider config))
        (pi-assistant-message (list (pi-text-block "pong")) "stop")
      ) ;lambda
    ) ;pi-probe-node
  ) ;check-true
  (check (car captured) => "gprov")
  (let ((cfg (cadr captured)))
    (check (pi-cfg-ref cfg 'model-id) => "plain")
    (check (pi-cfg-ref cfg 'api-key) => "gprov-secret")
    (let ((hdr (pi-cfg-ref cfg 'headers)))
      (check (cdr (assoc "x-goog-api-key" hdr)) => "${API_KEY}")
    ) ;let
    (check (pi-cfg-ref cfg 'provider-api) => "openai-completions")
    (let ((meta (pi-cfg-ref cfg 'model-meta)))
      (check (pi-model-metadata-context-window meta) => 123456)
      (check (pi-model-metadata-matched? meta) => #t)
    ) ;let
  ) ;let
  ;; 探活成功不写 FAIL 日志
  (check-false (file-exists? (path->string (resolve-alarm-log-path TMP-DIR))))
) ;let

;; 7. 白名单边界保持不变：gprov/other 模型文件存在但不在 gprov 的 models 白名单内，
;; 普通显式模型路由仍按白名单外模型拒绝（pi-config-error）。
(let* ((args (parse-pi-args (list "--provider" "gprov" "--model" "other" "--no-tools"))
       ) ;args
       (env `(("PI_CODING_AGENT_DIR" . ,TMP-DIR)))
      ) ;
  (check-catch 'pi-config-error (resolve-pi-config args env))
) ;let*

;; 8. 未启用候选探活失败：模型文件存在但不在 providers/<provider>.json 的
;; models 白名单内时，%probe-node-config 解析抛 pi-config-error，由 pi-probe-node
;; 的外层 catch 收敛为 #f 并记一条 [FAIL]，错误文本保留原始的
;; "Model ... is not available for provider ..." 原因；未启用节点不进入探活请求桩。
(reset-log!)
(let ((disabled-node (make-chain-node "gprov" "other" "off")) (probe-called #f))
  (check-false (pi-probe-node disabled-node
                 1000
                 TMP-DIR
                 (lambda args (set! probe-called #t) (pi-assistant-message '() "stop"))
               ) ;pi-probe-node
  ) ;check-false
  ;; 配置解析失败发生在 request-fn 调用之前，探活请求桩不应被调用
  (check-false probe-called)
  (let ((content (log-text)))
    (check-true (string-contains? content " [FAIL] provider=gprov model=other "))
    (check-true (string-contains? content "is not available for provider"))
    ;; 错误分类保留原始 tag，便于诊断
    (check-true (string-contains? content "error=config-error"))
  ) ;let
) ;let

(when (file-exists? TMP-DIR)
  (rmtree TMP-DIR #t)
) ;when

(check-report)
