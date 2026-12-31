;; extension
;; orca-agent-status 端到端验证：启动本地 stub hook 服务器，加载扩展并触发
;; session_start/agent_start/agent_end，确认 hook 端点收到对应事件。本文件
;; 证明 gfcode 通过自身扩展机制把 ready/working/idle 状态真实上报到 Orca hook。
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
  (liii string)
  (liii path)
  (liii os)
  (liii time)
  (liii subprocess)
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

(define (stub-server-path)
  (let ((test-path (path-resolve "tests/gfcode/orca-agent-status/e2e-test.scm")))
    (path->string
      (path-resolve
        (path-join
          (path-parent (path-parent (path-parent (path-parent test-path))))
          "tests"
          "gfcode"
          "orca-agent-status"
          "stub-hook-server.py"
        ) ;path-join
      ) ;path-resolve
    ) ;path->string
  ) ;let
) ;define

(define (tmp-dir-for prefix)
  (path->string
    (path-resolve (string-append prefix (number->string (pi-current-monotonic-millis)))
    ) ;path-resolve
  ) ;path->string
) ;define

(define (read-file-lines path)
  (if (path-exists? path)
    (call-with-input-file path
      (lambda (port)
        (let loop
          ((acc '()))
          (let ((line (read-line port)))
            (if (eof-object? line) (reverse acc) (loop (cons line acc)))
          ) ;let
        ) ;let
      ) ;lambda
    ) ;call-with-input-file
    '()
  ) ;if
) ;define

(define (parse-port line)
  (if (and (string? line) (string-starts? line "PORT:"))
    (string->number (string-trim-both (substring line 5 (string-length line))))
    #f
  ) ;if
) ;define

(define (wait-for-port proc)
  (let loop
    ((n 0))
    (sleep 0.05)
    (let ((line (process-read-line proc :stream 'stdout)))
      (let ((port (parse-port line)))
        (cond (port port)
              ((< n 200) (loop (+ n 1)))
              (else #f)
        ) ;cond
      ) ;let
    ) ;let
  ) ;let
) ;define

(let* ((saved-pane (get-environment-variable "ORCA_PANE_KEY"))
       (saved-endpoint (get-environment-variable "ORCA_AGENT_HOOK_ENDPOINT"))
       (tmp-dir (tmp-dir-for "/tmp/gfcode-orca-e2e-srv-"))
       (_ (mkdir tmp-dir))
       (log-file (path->string (path-join (path tmp-dir) "hook.log")))
       (proc (process-spawn (list "python3" (stub-server-path) log-file)
               :stdout 'pipe
               :stderr 'discard
             ) ;process-spawn
       ) ;proc
       (port (wait-for-port proc))
      ) ;
  (check-true (and (integer? port) (> port 0)))
  (let ((endpoint-file (path->string (path-join (path tmp-dir) "endpoint.env"))))
    (call-with-output-file endpoint-file
      (lambda (p)
        (display "ORCA_AGENT_HOOK_PORT=" p)
        (display port p)
        (newline p)
        (display "ORCA_AGENT_HOOK_TOKEN=e2e-tok\n" p)
      ) ;lambda
    ) ;call-with-output-file
    (putenv "ORCA_PANE_KEY" "e2e-pane")
    (putenv "ORCA_AGENT_HOOK_ENDPOINT" endpoint-file)
    (let* ((reg (make-extension-registry))
           (api (make-extension-api reg))
           (res (pi-load-extension (get-status-path) api))
           (ctx
             (make-extension-context
               :session-id "/tmp/nonexistent-e2e.jsonl"
               :cwd        "."
               :model      #f
               :registry   reg
               :extra
               (list (cons 'get-request-model (lambda () (cons "p" "m"))))
               :notify #f
               :has-ui #f
             ) ;make-extension-context
           ) ;ctx
          ) ;
      (check (eq? (cdr (assq 'status res)) 'ok) => #t)
      (pi-emit! ctx 'session_start (list (cons 'session-id "/tmp/x.jsonl")))
      (pi-emit! ctx 'agent_start '())
      (pi-emit! ctx 'agent_end (list (cons 'messages '())))
      (sleep 1)
      (let ((events (read-file-lines log-file)))
        (check-true (if (member "session_start" events) #t #f))
        (check-true (if (member "agent_start" events) #t #f))
        (check-true (if (member "agent_end" events) #t #f))
      ) ;let
    ) ;let*
  ) ;let
  (process-kill proc)
  (process-close proc)
  (if saved-pane (putenv "ORCA_PANE_KEY" saved-pane) (unsetenv "ORCA_PANE_KEY"))
  (if saved-endpoint
    (putenv "ORCA_AGENT_HOOK_ENDPOINT" saved-endpoint)
    (unsetenv "ORCA_AGENT_HOOK_ENDPOINT")
  ) ;if
  (rmdir tmp-dir)
) ;let*

(check-report)
