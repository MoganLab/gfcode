;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License.
;;
;;
;; Orca agent-status 扩展：把 gfcode 的会话生命周期事件
;; （session_start、before_agent_start、agent_start、agent_end、agent_settled）
;; 通过 HTTP POST 上报到 Orca 的 agent hook 端点
;; （http://127.0.0.1:<port>/hook/pi），让 Orca 能观测 ready/working/idle 状态。
;;
;; 仅在检测到 Orca 面板环境（ORCA_PANE_KEY）时激活；非 Orca 环境保持原有行为，
;; 不产生任何全局副作用。Hook 坐标优先取自 ORCA_AGENT_HOOK_ENDPOINT 指向的
;; 环境文件（KEY=VALUE 行），回退到进程环境变量 ORCA_AGENT_HOOK_PORT/
;; ORCA_AGENT_HOOK_TOKEN/ORCA_AGENT_HOOK_ENV/ORCA_AGENT_HOOK_VERSION。
;;
;; Hook 请求体与 Orca 管理的 TypeScript Pi 扩展（orca-agent-status.ts）保持一致：
;;   {paneKey, launchToken, tabId, worktreeId, env, version,
;;    payload: {hook_event_name, session_id, session_file, model, ...extra}}
;; session_id 取自会话文件头，session_file 取自扩展上下文的 session-id 字段，
;; model 取自上下文 extra 中的 get-request-model（provider/id 形态）。
;;
;; 所有上报均为同步 http-post（localhost hook 正常响应在毫秒级，2 秒超时仅作
;; 失败兜底），hook 失败只记录日志，绝不抛出，保证不会拖垮 agent 主循环
;; （pi-emit! 的 listener 容错再加一层）。同步而非异步是为了保证 agent_end 等
;; 结束事件在进程空闲前可靠送达 Orca hook。

(define-library (gfcode orca-agent-status)
  (import (scheme base)
    (scheme char)
    (scheme process-context)
    (liii string)
    (liii list)
    (liii path)
    (liii os)
    (liii json)
    (liii http)
    (liii pi code core extensions)
    (liii pi code core session-manager)
    (liii pi ai log)
  ) ;import
  (export extension orca-coords orca-build-body orca-event-name
    orca-read-endpoint-file
  ) ;export
  (begin

    (define (%env name)
      (let ((v (get-environment-variable name)))
        (and (string? v) (not (string-null? (string-trim-both v))) v)
      ) ;let
    ) ;define

    (define (%read-endpoint-file path)
      (catch #t
        (lambda ()
          (call-with-input-file path
            (lambda (port)
              (let loop
                ((acc '()))
                (let ((line (read-line port)))
                  (if (eof-object? line) (reverse acc) (loop (cons (%parse-env-line line) acc)))
                ) ;let
              ) ;let
            ) ;lambda
          ) ;call-with-input-file
        ) ;lambda
        (lambda args '())
      ) ;catch
    ) ;define

    (define (%strip-set-prefix s)
      (if (string-starts? s "set ") (substring s 4 (string-length s)) s)
    ) ;define

    (define (%valid-env-key? key)
      (let loop
        ((i 0))
        (if (= i (string-length key))
          (> i 0)
          (let ((c (string-ref key i)))
            (if (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_))
              (loop (+ i 1))
              #f
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%parse-env-line line)
      (let ((trimmed (string-trim-both line)))
        (if (or (string-null? trimmed) (char=? (string-ref trimmed 0) #\#))
          #f
          (let* ((body (%strip-set-prefix trimmed)) (eq-pos (string-position "=" body)))
            (if (and eq-pos (> eq-pos 0))
              (let ((key (substring body 0 eq-pos))
                    (val (substring body (+ eq-pos 1) (string-length body)))
                   ) ;
                (if (%valid-env-key? key) (cons key val) #f)
              ) ;let
              #f
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (orca-read-endpoint-file path)
      (call-with-input-file path
        (lambda (port)
          (let loop
            ((acc '()))
            (let ((line (read-line port)))
              (if (eof-object? line) (reverse acc) (loop (cons (%parse-env-line line) acc)))
            ) ;let
          ) ;let
        ) ;lambda
      ) ;call-with-input-file
    ) ;define

    (define (%endpoint-value file-env name fallback)
      (let ((p (and (list? file-env) (assoc name file-env))))
        (if
          (and p (string? (cdr p)) (not (string-null? (cdr p))))
          (cdr p)
          fallback
        ) ;if
      ) ;let
    ) ;define

    (define (orca-coords endpoint-path env-alist)
      (let* ((file-env (if endpoint-path (%read-endpoint-file endpoint-path) '()))
             (lookup
               (lambda (name) (let ((p (assoc name env-alist))) (and p (cdr p))))
             ) ;lookup
             (port (%endpoint-value file-env
                     "ORCA_AGENT_HOOK_PORT"
                     (lookup "ORCA_AGENT_HOOK_PORT")
                   ) ;%endpoint-value
             ) ;port
             (token (%endpoint-value file-env
                      "ORCA_AGENT_HOOK_TOKEN"
                      (lookup "ORCA_AGENT_HOOK_TOKEN")
                    ) ;%endpoint-value
             ) ;token
            ) ;
        (if (and port
              token
              (string? port)
              (string? token)
              (not (string-null? port))
              (not (string-null? token))
            ) ;and
          (list (cons 'port port)
            (cons 'token token)
            (cons 'env
              (or (%endpoint-value file-env "ORCA_AGENT_HOOK_ENV" (lookup "ORCA_AGENT_HOOK_ENV"))
                ""
              ) ;or
            ) ;cons
            (cons 'version
              (or (%endpoint-value file-env
                    "ORCA_AGENT_HOOK_VERSION"
                    (lookup "ORCA_AGENT_HOOK_VERSION")
                  ) ;%endpoint-value
                ""
              ) ;or
            ) ;cons
          ) ;list
          #f
        ) ;if
      ) ;let*
    ) ;define

    (define (%make-coords)
      (orca-coords (%env "ORCA_AGENT_HOOK_ENDPOINT")
        (list (cons "ORCA_AGENT_HOOK_PORT" (%env "ORCA_AGENT_HOOK_PORT"))
          (cons "ORCA_AGENT_HOOK_TOKEN" (%env "ORCA_AGENT_HOOK_TOKEN"))
          (cons "ORCA_AGENT_HOOK_ENV" (%env "ORCA_AGENT_HOOK_ENV"))
          (cons "ORCA_AGENT_HOOK_VERSION" (%env "ORCA_AGENT_HOOK_VERSION"))
        ) ;list
      ) ;orca-coords
    ) ;define

    (define (%session-file ctx)
      (let ((sid (and ctx (extension-context-session-id ctx))))
        (and (string? sid) (not (string-null? sid)) sid)
      ) ;let
    ) ;define

    (define (%session-id ctx)
      (let ((file (%session-file ctx)))
        (and file
          (path-exists? file)
          (catch #t (lambda () (read-session-id file)) (lambda args #f))
        ) ;and
      ) ;let
    ) ;define

    (define (%model-string ctx)
      (let* ((extra (and ctx (extension-context-extra ctx)))
             (entry (and (list? extra) (assq 'get-request-model extra)))
             (getter (and entry (procedure? (cdr entry)) (cdr entry)))
            ) ;
        (let ((model (and getter (catch #t getter (lambda args #f)))))
          (and (pair? model)
            (string? (car model))
            (string? (cdr model))
            (string-append (car model) "/" (cdr model))
          ) ;and
        ) ;let
      ) ;let*
    ) ;define

    (define (%metadata ctx)
      (let ((sid (%session-id ctx)) (file (%session-file ctx)) (model (%model-string ctx)))
        (let ((base (if sid (list (cons "session_id" sid)) '())))
          (let ((with-file (if file (cons (cons "session_file" file) base) base)))
            (if model (cons (cons "model" model) with-file) with-file)
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (%payload hook-event ctx extra)
      (let ((meta (%metadata ctx)))
        (append (list (cons "hook_event_name" hook-event)) meta extra)
      ) ;let
    ) ;define

    (define (orca-build-body coords hook-event ctx extra pane-alist)
      (let ((pane-lookup
              (lambda (name) (let ((p (assoc name pane-alist))) (if p (cdr p) "")))
            ) ;pane-lookup
           ) ;
        (json->string
          (list (cons "paneKey" (pane-lookup "ORCA_PANE_KEY"))
            (cons "launchToken" (pane-lookup "ORCA_AGENT_LAUNCH_TOKEN"))
            (cons "tabId" (pane-lookup "ORCA_TAB_ID"))
            (cons "worktreeId" (pane-lookup "ORCA_WORKTREE_ID"))
            (cons "env" (cdr (assq 'env coords)))
            (cons "version" (cdr (assq 'version coords)))
            (cons "payload" (%payload hook-event ctx extra))
          ) ;list
          :compact #t
        ) ;json->string
      ) ;let
    ) ;define

    (define (%post-body coords hook-event ctx extra)
      (orca-build-body coords
        hook-event
        ctx
        extra
        (list (cons "ORCA_PANE_KEY" (or (%env "ORCA_PANE_KEY") ""))
          (cons "ORCA_AGENT_LAUNCH_TOKEN" (or (%env "ORCA_AGENT_LAUNCH_TOKEN") ""))
          (cons "ORCA_TAB_ID" (or (%env "ORCA_TAB_ID") ""))
          (cons "ORCA_WORKTREE_ID" (or (%env "ORCA_WORKTREE_ID") ""))
        ) ;list
      ) ;orca-build-body
    ) ;define

    (define (%post! coords hook-event ctx extra)
      (let* ((port (cdr (assq 'port coords)))
             (token (cdr (assq 'token coords)))
             (url (string-append "http://127.0.0.1:" port "/hook/pi"))
             (body (%post-body coords hook-event ctx extra))
             (headers (list (cons "Content-Type" "application/json")
                        (cons "X-Orca-Agent-Hook-Token" token)
                      ) ;list
             ) ;headers
            ) ;
        (catch #t
          (lambda () (http-post url :data body :headers headers :timeout 2))
          (lambda (key . args)
            (pi-log-error! (string-append "orca-agent-status post failed event="
                             hook-event
                             " error="
                             (object->string key)
                             ": "
                             (object->string args)
                           ) ;string-append
            ) ;pi-log-error!
          ) ;lambda
        ) ;catch
      ) ;let*
    ) ;define

    (define (%maybe-post! hook-event ctx extra)
      (let ((coords (%make-coords)))
        (when coords
          (%post! coords hook-event ctx extra)
        ) ;when
      ) ;let
    ) ;define

    (define (%event-reason payload)
      (let ((p (and (pair? payload) (assq 'reason payload))))
        (and p (cdr p))
      ) ;let
    ) ;define

    (define (orca-event-name event-sym)
      (let ((s (if (symbol? event-sym) (symbol->string event-sym) event-sym)))
        (cond ((or (string=? s "session_start")
                 (string=? s "before_agent_start")
                 (string=? s "agent_start")
                 (string=? s "agent_end")
                 (string=? s "agent_settled")
               ) ;or
               s
              ) ;
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (extension api . opt-context)
      (when (%env "ORCA_PANE_KEY")
        (let ((on-session-start
                (lambda (payload ctx)
                  (let ((reason (%event-reason payload)))
                    (unless (equal? reason 'reload)
                      (%maybe-post! "session_start" ctx '())
                    ) ;unless
                  ) ;let
                ) ;lambda
              ) ;on-session-start
              (on-before-agent-start
                (lambda (payload ctx)
                  (let ((prompt (let ((p (assq 'prompt payload))) (if p (cdr p) ""))))
                    (%maybe-post! "before_agent_start" ctx (list (cons "prompt" prompt)))
                  ) ;let
                ) ;lambda
              ) ;on-before-agent-start
              (on-agent-start (lambda (payload ctx) (%maybe-post! "agent_start" ctx '())))
              (on-agent-end
                (lambda (payload ctx)
                  (let ((will-continue (let ((p (assq 'willContinue payload))) (and p (cdr p)))))
                    (unless will-continue
                      (%maybe-post! "agent_end" ctx '())
                    ) ;unless
                  ) ;let
                ) ;lambda
              ) ;on-agent-end
              (on-agent-settled (lambda (payload ctx) (%maybe-post! "agent_settled" ctx '())))
             ) ;
          (pi-on! api 'session_start on-session-start)
          (pi-on! api 'before_agent_start on-before-agent-start)
          (pi-on! api 'agent_start on-agent-start)
          (pi-on! api 'agent_end on-agent-end)
          (pi-on! api 'agent_settled on-agent-settled)
        ) ;let
      ) ;when
      "orca-agent-status-loaded"
    ) ;define

  ) ;begin
) ;define-library
