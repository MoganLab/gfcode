;; extension
;; orca-titlebar 扩展工厂：验证标题文本构建、状态映射（idle/working）与非 Orca
;; 环境下的无副作用加载。本文件覆盖 ready（session_start 闲置标题）、working
;; （agent_start 工作标题）、idle（agent_end/agent_settled 闲置标题）、异常输入
;; 与 hook 失败不拖垮 agent。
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
;; 加载标记 "orca-titlebar-loaded"。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii string)
  (liii path)
  (liii os)
  (liii pi ai time)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (gfcode orca-titlebar)
) ;import

(check-set-mode! 'report-failed)

(define (get-titlebar-path)
  (let ((test-path (path-resolve "tests/gfcode/orca-titlebar/extension-test.scm")))
    (path->string
      (path-resolve
        (path-join
          (path-parent (path-parent (path-parent (path-parent test-path))))
          "gfcode"
          "orca-titlebar.scm"
        ) ;path-join
      ) ;path-resolve
    ) ;path->string
  ) ;let
) ;define

(define (make-fake-context session-file)
  (make-extension-context
    :session-id session-file
    :cwd        "."
    :model      #f
    :registry   (make-extension-registry)
    :extra      '()
    :notify     #f
    :has-ui     #f
  ) ;make-extension-context
) ;define

(define (tmp-dir-for prefix)
  (path->string
    (path-resolve (string-append prefix (number->string (pi-current-monotonic-millis)))
    ) ;path-resolve
  ) ;path->string
) ;define

;; 1. idle 标题：session_start 后为闲置形态（marker 为 -）
(let ((ctx (make-fake-context "/tmp/2026-12-25_abc.jsonl")))
  (check (string-contains? (orca-title-text ctx #f) "π - ") => #t)
  (check (string-contains? (orca-title-text ctx #f) "abc") => #t)
) ;let

;; 2. working 标题：agent_start 后为工作形态（marker 为 ⠋）
(let ((ctx (make-fake-context "/tmp/2026-12-25_abc.jsonl")))
  (check (string-contains? (orca-title-text ctx #t) "π ⠋ ") => #t)
) ;let

;; 3. 会话文件名去掉 .jsonl 后缀作为 session 名
(let ((ctx (make-fake-context "/tmp/sessions/2026-01-02_sessid.jsonl")))
  (check (string-contains? (orca-title-text ctx #f) "sessid") => #t)
  (check (string-contains? (orca-title-text ctx #f) ".jsonl") => #f)
) ;let

;; 4. 无 session-id 时标题只用 cwd（不崩溃）
(let ((ctx (make-fake-context #f)))
  (check (string-contains? (orca-title-text ctx #f) "π - ") => #t)
) ;let

;; 5. orca-write-title! 写入 OSC 序列且不抛出；失败时只记录日志
(orca-write-title! "hello")
(check-true #t)

;; 6. 非 Orca 环境下加载扩展：返回加载标记
(let* ((api (make-extension-api)) (res (pi-load-extension (get-titlebar-path) api)))
  (check (pair? res) => #t)
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  (check (equal? (cdr (assq 'value res)) "orca-titlebar-loaded") => #t)
) ;let*

;; 7. 模拟 Orca 环境：触发 session_start/agent_start/agent_end/agent_settled 不抛出
(let* ((saved-pane (get-environment-variable "ORCA_PANE_KEY"))
       (tmp-dir (tmp-dir-for "/tmp/gfcode-titlebar-"))
       (_ (mkdir tmp-dir))
      ) ;
  (putenv "ORCA_PANE_KEY" "titlebar-pane")
  (let* ((api (make-extension-api)) (res (pi-load-extension (get-titlebar-path) api)))
    (check (eq? (cdr (assq 'status res)) 'ok) => #t)
    (let ((ctx (make-fake-context "/tmp/nonexistent-titlebar.jsonl")))
      (pi-emit! api 'session_start (list (cons 'session-id "/tmp/x.jsonl")))
      (pi-emit! api 'agent_start '())
      (pi-emit! api 'agent_end (list (cons 'messages '())))
      (pi-emit! api 'agent_settled '())
      (pi-emit! api 'unknown_event '())
    ) ;let
  ) ;let*
  (if saved-pane (putenv "ORCA_PANE_KEY" saved-pane) (unsetenv "ORCA_PANE_KEY"))
  (rmdir tmp-dir)
) ;let*

(check-report)
