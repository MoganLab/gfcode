;; pi-all-in-one-request-stream
;; 验证链式切换到 OAuth 节点时，请求配置保留完整的认证与刷新能力。
;;
;; 语法
;; ----
;; (pi-all-in-one-request-stream provider config messages system-prompt
;;   tools on-event timeout [probe-fn request-fn])
;;
;; 参数
;; ----
;; provider : string
;; 元供应商标识 all-in-one。
;; config : <pi-config>
;; 测试用 alist 配置，指定隔离配置目录和 oauth-chain。
;; messages : list
;; 主会话消息。
;; system-prompt、tools、on-event、timeout : any
;; 原样传给节点请求函数。
;; probe-fn、request-fn : procedure (可选)
;; 测试用预检与节点请求函数。
;;
;; 返回值
;; ----
;; <pi-assistant-message>
;; OAuth 节点成功返回 stop；节点配置携带当前 access token、OAuth store、
;; 请求认证函数和刷新函数，并启用 OAuth 刷新。测试不调用真实 OAuth 服务。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii path)
  (liii shutil)
  (liii string)
  (liii pi ai message)
  (liii pi ai keyring)
  (liii pi ai time)
  (liii pi code all-in-one request)
  (liii pi code all-in-one state)
) ;import

(check-set-mode! 'report-failed)

(define TMP-DIR
  (path->string
    (path-join (path-temp-dir)
      (string-append "aio-oauth-node-test-" (number->string (getpid)))
    ) ;path-join
  ) ;path->string
) ;define

(when (file-exists? TMP-DIR)
  (rmtree TMP-DIR #t)
) ;when
(path-mkdir (path (path-join TMP-DIR "models" "stub")) :parents #t :exist-ok #t)
(path-mkdir (path (path-join TMP-DIR "models" "kimi-coding"))
  :parents  #t
  :exist-ok #t
) ;path-mkdir
(path-write-text (path->string (path-join TMP-DIR "all-in-one.json"))
  "{\"provider\":\"all-in-one\",\"continuous\":false,\"chains\":[{\"id\":\"oauth-chain\",\"nodes\":[{\"provider\":\"stub\",\"model\":\"one\"},{\"provider\":\"kimi-coding\",\"model\":\"k3.1-pro\"}]}]}"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "providers.json"))
  "[\"stub\",\"kimi-coding\"]"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "auth.json"))
  (string-append "{\"stub\":{\"type\":\"api_key\",\"key\":\"fixture-key\"},"
    "\"kimi-coding\":{\"type\":\"oauth\",\"access\":\"oauth-access\","
    "\"refresh\":\"oauth-refresh\",\"expires\":"
    (number->string (+ (pi-current-time-millis) 3600000))
    "}}"
  ) ;string-append
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "stub.json"))
  "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"one\"]}"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "stub" "one.json"))
  "{\"id\":\"one\",\"name\":\"one\"}"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "kimi-coding.json"))
  "{\"api\":\"openai-completions\",\"baseUrl\":\"https://api.kimi.com/coding\",\"models\":[\"k3.1-pro\"]}"
) ;path-write-text
(path-write-text (path->string (path-join TMP-DIR "models" "kimi-coding" "k3.1-pro.json"))
  "{\"id\":\"k3.1-pro\",\"name\":\"Kimi K3.1 Pro\",\"reasoning\":true}"
) ;path-write-text

;; 首节点失败后切换 OAuth 节点；真实请求与默认探活共用该节点配置。
;; 缺失 oauth-store/request-oauth-key 时会退回旧 access 快照，
;; 缺失 refresh-oauth-key 时 401 不能刷新。
(pi-chain-reset-state!)
(let ((captured #f))
  (let ((response
          (pi-all-in-one-request-stream "all-in-one"
            (list (cons 'provider "all-in-one")
              (cons 'model-id "oauth-chain")
              (cons 'config-dir TMP-DIR)
            ) ;list
            (list (pi-user-message "ping"))
            ""
            '()
            #f
            30
            (lambda (node timeout-ms dir request-fn) #t)
            (lambda (provider node-cfg messages system-prompt tools on-event timeout)
              (if (equal? provider "kimi-coding")
                (begin
                  (set! captured node-cfg)
                  (pi-assistant-message (list (pi-text-block "pong")) "stop")
                ) ;begin
                (pi-assistant-message '() :stop-reason "error" :error-message "HTTP 503")
              ) ;if
            ) ;lambda
          ) ;pi-all-in-one-request-stream
        ) ;response
       ) ;
    (check (pi-assistant-message-stop-reason response) => "stop")
    (check (pi-request-api-key captured) => "oauth-access")
    (check-true (procedure? (cdr (assoc 'request-oauth-key captured))))
    (check-true (procedure? (cdr (assoc 'refresh-oauth-key captured))))
    (check-true (pi-oauth-refresh-enabled? captured))
    (check-false (not (cdr (assoc 'oauth-store captured))))
  ) ;let
) ;let

(when (file-exists? TMP-DIR)
  (rmtree TMP-DIR #t)
) ;when

(check-report)
