;; extension
;; orca-agent-status 扩展工厂：验证 Orca hook 坐标解析、请求体构建、
;; 事件名映射与非 Orca 环境下的无副作用加载。本文件覆盖 ready/working/idle
;; 事件名映射、endpoint 文件解析、异常输入与 hook 失败不抛出。
;;
;; 语法
;; ----
;; (extension api . opt-context)
;;
;; 参数
;; ----
;; api : extension-api?
;; 扩展宿主 API 实例。
;;
;; opt-context : extension-context（可选）
;; 扩展上下文。
;;
;; 返回值
;; ----
;; string?
;; 加载标记 "orca-agent-status-loaded"。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii list)
  (liii path)
  (liii string)
  (liii json)
  (liii os)
  (liii pi ai time)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (gfcode orca-agent-status)
) ;import

(check-set-mode! 'report-failed)

(define (get-status-path)
  (let ((test-path (path-resolve "tests/gfcode/orca-agent-status/extension-test.scm")))
    (path->string
      (path-resolve
        (path-join
          (path-parent (path-parent (path-parent (path-parent test-path))))
          "gfcode"
          "orca-agent-status.scm"
        ) ;path-join
      ) ;path-resolve
    ) ;path->string
  ) ;let
) ;define

(define (make-fake-context session-file model-pair)
  (make-extension-context
    :session-id session-file
    :cwd        "."
    :model      #f
    :registry   (make-extension-registry)
    :extra      (list (cons 'get-request-model (lambda () model-pair)))
    :notify     #f
    :has-ui     #f
  ) ;make-extension-context
) ;define

(define (env-coords-list)
  (list (cons "ORCA_AGENT_HOOK_PORT" "9090")
    (cons "ORCA_AGENT_HOOK_TOKEN" "secret")
    (cons "ORCA_AGENT_HOOK_ENV" "staging")
    (cons "ORCA_AGENT_HOOK_VERSION" "v1")
  ) ;list
) ;define

(define (write-line! port text)
  (display text port)
  (newline port)
) ;define

(define (write-endpoint-file path)
  (call-with-output-file path
    (lambda (port)
      (write-line! port "ORCA_AGENT_HOOK_PORT=7070")
      (write-line! port "set ORCA_AGENT_HOOK_TOKEN=tok-from-file")
      (write-line! port "# a comment line")
      (write-line! port "ORCA_AGENT_HOOK_ENV=prod")
    ) ;lambda
  ) ;call-with-output-file
) ;define

(define (tmp-dir-for prefix)
  (path->string
    (path-resolve (string-append prefix (number->string (pi-current-monotonic-millis)))
    ) ;path-resolve
  ) ;path->string
) ;define

;; 1. orca-event-name 把已知事件映射为同名 hook 事件名，未知事件返回 #f
(check (orca-event-name 'session_start) => "session_start")
(check (orca-event-name 'before_agent_start) => "before_agent_start")
(check (orca-event-name 'agent_start) => "agent_start")
(check (orca-event-name 'agent_end) => "agent_end")
(check (orca-event-name 'agent_settled) => "agent_settled")
(check (orca-event-name "agent_start") => "agent_start")
(check (orca-event-name 'unknown_event) => #f)

;; 2. 缺少端口或令牌时 orca-coords 返回 #f
(check (orca-coords #f '()) => #f)
(check (orca-coords #f (list (cons "ORCA_AGENT_HOOK_PORT" "8080"))) => #f)

;; 3. 仅进程环境变量提供坐标时也能解析
(let ((coords (orca-coords #f (env-coords-list))))
  (check (cdr (assq 'port coords)) => "9090")
  (check (cdr (assq 'token coords)) => "secret")
  (check (cdr (assq 'env coords)) => "staging")
  (check (cdr (assq 'version coords)) => "v1")
) ;let

;; 4. endpoint 文件优先于环境变量；解析 POSIX KEY=VALUE 与 set KEY=VALUE 形态
(let* ((tmp-dir (tmp-dir-for "/tmp/gfcode-orca-test-"))
       (endpoint-file (path->string (path-join (path tmp-dir) "endpoint.env")))
       (_ (mkdir tmp-dir))
      ) ;
  (write-endpoint-file endpoint-file)
  (let ((entries (filter pair? (orca-read-endpoint-file endpoint-file))))
    (check (cdr (assoc "ORCA_AGENT_HOOK_PORT" entries)) => "7070")
    (check (cdr (assoc "ORCA_AGENT_HOOK_TOKEN" entries)) => "tok-from-file")
    (check (cdr (assoc "ORCA_AGENT_HOOK_ENV" entries)) => "prod")
  ) ;let
  (let ((coords (orca-coords endpoint-file
                  (list (cons "ORCA_AGENT_HOOK_PORT" "1111")
                    (cons "ORCA_AGENT_HOOK_TOKEN" "envtok")
                    (cons "ORCA_AGENT_HOOK_ENV" "staging")
                    (cons "ORCA_AGENT_HOOK_VERSION" "v9")
                  ) ;list
                ) ;orca-coords
        ) ;coords
       ) ;
    (check (cdr (assq 'port coords)) => "7070")
    (check (cdr (assq 'token coords)) => "tok-from-file")
    (check (cdr (assq 'env coords)) => "prod")
    (check (cdr (assq 'version coords)) => "v9")
  ) ;let
  (rmdir tmp-dir)
) ;let*

;; 5. 不存在的 endpoint 文件容错：回退到环境变量坐标
(let ((coords (orca-coords "/nonexistent/gfcode-orca-endpoint.env"
                (list (cons "ORCA_AGENT_HOOK_PORT" "4242")
                  (cons "ORCA_AGENT_HOOK_TOKEN" "fallback-tok")
                ) ;list
              ) ;orca-coords
      ) ;coords
     ) ;
  (check (cdr (assq 'port coords)) => "4242")
  (check (cdr (assq 'token coords)) => "fallback-tok")
) ;let

;; 6. orca-build-body 生成符合 Orca hook 约定的 JSON 请求体
(let* ((coords (list (cons 'port "8080")
                 (cons 'token "tok")
                 (cons 'env "e")
                 (cons 'version "v")
               ) ;list
       ) ;coords
       (ctx (make-fake-context "/tmp/fake-session.jsonl" (cons "google" "gemini-2.5-pro"))
       ) ;ctx
       (pane (list (cons "ORCA_PANE_KEY" "pane-1")
               (cons "ORCA_AGENT_LAUNCH_TOKEN" "launch-1")
               (cons "ORCA_TAB_ID" "tab-1")
               (cons "ORCA_WORKTREE_ID" "wt-1")
             ) ;list
       ) ;pane
       (body (orca-build-body coords "agent_start" ctx '() pane))
       (parsed (string->json body))
      ) ;
  (check (json-ref-string parsed "paneKey" "") => "pane-1")
  (check (json-ref-string parsed "launchToken" "") => "launch-1")
  (check (json-ref-string parsed "tabId" "") => "tab-1")
  (check (json-ref-string parsed "worktreeId" "") => "wt-1")
  (check (json-ref-string parsed "env" "") => "e")
  (check (json-ref-string parsed "version" "") => "v")
  (let ((payload (json-ref parsed "payload")))
    (check (json-ref-string payload "hook_event_name" "") => "agent_start")
    (check (json-ref-string payload "session_file" "") => "/tmp/fake-session.jsonl")
    (check (string? (json-ref-string payload "model" "")) => #t)
  ) ;let
) ;let*

;; 7. session_file 取自上下文 session-id；会话文件不存在时 session_id 为空
(let* ((coords (list (cons 'port "8080")
                 (cons 'token "tok")
                 (cons 'env "e")
                 (cons 'version "v")
               ) ;list
       ) ;coords
       (ctx (make-fake-context "/tmp/nonexistent-xyz.jsonl" #f))
       (pane (list (cons "ORCA_PANE_KEY" "p")
               (cons "ORCA_AGENT_LAUNCH_TOKEN" "")
               (cons "ORCA_TAB_ID" "")
               (cons "ORCA_WORKTREE_ID" "")
             ) ;list
       ) ;pane
       (body (orca-build-body coords "session_start" ctx '() pane))
       (parsed (string->json body))
       (payload (json-ref parsed "payload"))
      ) ;
  (check (json-ref-string payload "hook_event_name" "") => "session_start")
  (check (json-ref-string payload "session_file" "")
    =>
    "/tmp/nonexistent-xyz.jsonl"
  ) ;check
  (check (json-contains-key? payload "session_id") => #f)
  (check (json-contains-key? payload "model") => #f)
) ;let*

;; 8. 非 Orca 环境（无 ORCA_PANE_KEY）下加载扩展：不注册任何监听器，返回加载标记
(let* ((api (make-extension-api)) (res (pi-load-extension (get-status-path) api)))
  (check (pair? res) => #t)
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  (check (equal? (cdr (assq 'value res)) "orca-agent-status-loaded") => #t)
) ;let*

;; 9. 模拟 Orca 环境并触发 session_start/agent_start/agent_end：不抛出即可
;;    （指向不可达端口，证明 hook 失败不拖垮 agent）
(let* ((saved-pane (get-environment-variable "ORCA_PANE_KEY"))
       (saved-endpoint (get-environment-variable "ORCA_AGENT_HOOK_ENDPOINT"))
       (tmp-dir (tmp-dir-for "/tmp/gfcode-orca-e2e-"))
       (endpoint-file (path->string (path-join (path tmp-dir) "endpoint.env")))
       (_ (mkdir tmp-dir))
      ) ;
  (call-with-output-file endpoint-file
    (lambda (port)
      (write-line! port "ORCA_AGENT_HOOK_PORT=1")
      (write-line! port "ORCA_AGENT_HOOK_TOKEN=dead-tok")
    ) ;lambda
  ) ;call-with-output-file
  (putenv "ORCA_PANE_KEY" "e2e-pane")
  (putenv "ORCA_AGENT_HOOK_ENDPOINT" endpoint-file)
  (let* ((api (make-extension-api)) (res (pi-load-extension (get-status-path) api)))
    (check (eq? (cdr (assq 'status res)) 'ok) => #t)
    (let ((ctx (make-fake-context "/tmp/nonexistent-e2e.jsonl" (cons "p" "m"))))
      (pi-emit! api 'session_start (list (cons 'session-id "/tmp/x.jsonl")))
      (pi-emit! api 'before_agent_start (list (cons 'system-prompt "sys")))
      (pi-emit! api 'agent_start '())
      (pi-emit! api 'agent_end (list (cons 'messages '())))
      (pi-emit! api 'agent_settled '())
      (pi-emit! api 'unknown_event '())
    ) ;let
  ) ;let*
  (if saved-pane (putenv "ORCA_PANE_KEY" saved-pane) (unsetenv "ORCA_PANE_KEY"))
  (if saved-endpoint
    (putenv "ORCA_AGENT_HOOK_ENDPOINT" saved-endpoint)
    (unsetenv "ORCA_AGENT_HOOK_ENDPOINT")
  ) ;if
  (rmdir tmp-dir)
) ;let*

;; 10. pi-discover-extensions 发现 orca-agent-status 扩展（内置层）
(let ((entries (pi-discover-extensions)) (found #f))
  (for-each
    (lambda (e)
      (let ((path (cdr (assq 'path e))))
        (when (string-contains? path "orca-agent-status.scm")
          (set! found #t)
        ) ;when
      ) ;let
    ) ;lambda
    entries
  ) ;for-each
  (check-true found)
) ;let

(check-report)
