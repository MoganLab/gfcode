;; orca-build-body
;; 构建上报到 Orca agent hook 端点的 JSON 请求体，与 Orca 管理的
;; orca-agent-status.ts 保持一致。
;;
;; 语法
;; ----
;; (orca-build-body coords hook-event ctx extra pane-alist)
;;
;; 参数
;; ----
;; coords : list?
;; (orca-coords) 返回的坐标 alist，含 port/token/env/version。
;;
;; hook-event : string?
;; hook 事件名（如 session_start、agent_start）。
;;
;; ctx : (or #f extension-context?)
;; 扩展上下文，提供 session-id 与 model。
;;
;; extra : list?
;; 附加到 payload 的键值对。
;;
;; pane-alist : list?
;; 面板环境变量 alist（ORCA_PANE_KEY 等）。
;;
;; 返回值
;; ----
;; string?
;; 紧凑 JSON 请求体字符串。

(import (scheme base)
  (liii check)
  (liii string)
  (liii json)
  (liii path)
  (liii pi code core extensions)
  (gfcode orca-agent-status)
) ;import

(check-set-mode! 'report-failed)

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

;; 1. 生成符合 Orca hook 约定的 JSON 请求体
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

;; 2. session_file 取自上下文 session-id；会话文件不存在时 session_id 为空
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

(check-report)
