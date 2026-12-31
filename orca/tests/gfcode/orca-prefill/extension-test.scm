;; extension
;; orca-prefill 扩展工厂：验证预填文本读取、注入回调、一次性注入语义与非 Orca
;; 环境下的无副作用加载。本文件覆盖 ready（session_start 注入预填文本）、
;; 异常输入（空文本/无 ui 回调/回调抛错不拖垮 agent）。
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
;; 加载标记 "orca-prefill-loaded"。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii string)
  (liii path)
  (liii os)
  (liii pi ai time)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (gfcode orca-prefill)
) ;import

(check-set-mode! 'report-failed)

(define (get-prefill-path)
  (let ((test-path (path-resolve "tests/gfcode/orca-prefill/extension-test.scm")))
    (path->string
      (path-resolve
        (path-join
          (path-parent (path-parent (path-parent (path-parent test-path))))
          "gfcode"
          "orca-prefill.scm"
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

(define (make-ui-context ui-callback)
  (make-extension-context
    :session-id "/tmp/fake-prefill.jsonl"
    :cwd        "."
    :model      #f
    :registry   (make-extension-registry)
    :extra      (list (cons 'ui ui-callback))
    :notify     #f
    :has-ui     #f
  ) ;make-extension-context
) ;define

;; 1. orca-prefill-text 读取 ORCA_PI_PREFILL
(let ((saved (get-environment-variable "ORCA_PI_PREFILL")))
  (putenv "ORCA_PI_PREFILL" "hello world")
  (check (orca-prefill-text) => "hello world")
  (if saved (putenv "ORCA_PI_PREFILL" saved) (unsetenv "ORCA_PI_PREFILL"))
) ;let

;; 2. 无 ORCA_PI_PREFILL 时 orca-prefill-text 返回 #f
(let ((saved (get-environment-variable "ORCA_PI_PREFILL")))
  (unsetenv "ORCA_PI_PREFILL")
  (check (orca-prefill-text) => #f)
  (if saved (putenv "ORCA_PI_PREFILL" saved) (unsetenv "ORCA_PI_PREFILL"))
) ;let

;; 3. orca-inject! 通过 ui 回调发送 set-editor-text
(let ((captured #f))
  (let ((ctx
          (make-ui-context (lambda (key . args) (set! captured (cons key args)) #t))
        ) ;ctx
       ) ;
    (check (orca-inject! ctx "prefill me") => #t)
    (check (car captured) => 'set-editor-text)
    (check (cadr captured) => "prefill me")
  ) ;let
) ;let

;; 4. 空/空白文本不注入
(let ((called #f))
  (let ((ctx (make-ui-context (lambda (key . args) (set! called #t) #t))))
    (check (orca-inject! ctx "   ") => #f)
    (check called => #f)
    (check (orca-inject! ctx "") => #f)
    (check called => #f)
  ) ;let
) ;let

;; 5. 无 ui 回调时不注入、不抛出
(let ((ctx (make-ui-context #f)))
  (check (orca-inject! ctx "text") => #f)
) ;let

;; 6. ui 回调抛错时不传播，返回 #f
(let ((ctx (make-ui-context (lambda (key . args) (error 'boom "fail")))))
  (check (orca-inject! ctx "text") => #f)
) ;let

;; 7. 非 Orca 环境下加载扩展：返回加载标记
(let* ((api (make-extension-api)) (res (pi-load-extension (get-prefill-path) api)))
  (check (pair? res) => #t)
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  (check (equal? (cdr (assq 'value res)) "orca-prefill-loaded") => #t)
) ;let*

;; 8. 模拟 Orca 环境：session_start 注入一次并删除环境变量，再次触发不重复注入
(let* ((saved-pane (get-environment-variable "ORCA_PANE_KEY"))
       (saved-prefill (get-environment-variable "ORCA_PI_PREFILL"))
       (tmp-dir (tmp-dir-for "/tmp/gfcode-prefill-"))
       (_ (mkdir tmp-dir))
      ) ;
  (putenv "ORCA_PANE_KEY" "prefill-pane")
  (putenv "ORCA_PI_PREFILL" "initial prompt")
  (let ((inject-count 0))
    (let* ((ui-callback (lambda (key . args) (set! inject-count (+ inject-count 1)) #t))
           (reg (make-extension-registry))
           (api (make-extension-api reg))
           (res (pi-load-extension (get-prefill-path) api))
           (ctx (make-extension-context
                  :session-id "/tmp/x.jsonl"
                  :cwd        "."
                  :model      #f
                  :registry   reg
                  :extra      (list (cons 'ui ui-callback))
                  :notify     #f
                  :has-ui     #f
                ) ;make-extension-context
           ) ;ctx
          ) ;
      (check (eq? (cdr (assq 'status res)) 'ok) => #t)
      (pi-emit! ctx 'session_start (list (cons 'session-id "/tmp/x.jsonl")))
      (check inject-count => 1)
      (check (get-environment-variable "ORCA_PI_PREFILL") => #f)
      (pi-emit! ctx 'session_start (list (cons 'session-id "/tmp/x.jsonl")))
      (check inject-count => 1)
    ) ;let*
  ) ;let
  (if saved-pane (putenv "ORCA_PANE_KEY" saved-pane) (unsetenv "ORCA_PANE_KEY"))
  (if saved-prefill
    (putenv "ORCA_PI_PREFILL" saved-prefill)
    (unsetenv "ORCA_PI_PREFILL")
  ) ;if
  (rmdir tmp-dir)
) ;let*

(check-report)
