;; pi-worker-handle-job extension_command 模型传播
;; /review 等扩展命令必须复用会话内当前选择的模型，而不是回退到
;; 启动时的默认模型。extension_command 分支安装与普通任务一致的
;; prepare-request：每次请求前从 eff-box / request-selection-chan 读取
;; 最新模型。本测试验证该接线——派发扩展命令时 config 携带 prepare-request，
;; 调用它返回 eff-box 中切换后的模型。
;;
;; 语法
;; ----
;; (pi-worker-handle-job job parsed cfg sfile-box event-chan abort-chan
;;   steering-chan follow-up-chan eff-box req-sel-chan)
;;
;; 参数
;; ----
;; job : pair?
;; (extension_command name args) 形式的任务。
;; parsed : alist?
;; worker CLI 参数。
;; cfg : alist?
;; worker 运行配置。
;; sfile-box : vector?
;; 会话文件盒。
;; event-chan : chan?
;; TUI 事件通道。
;; abort-chan : chan?
;; ESC 中止信号通道。
;; eff-box : vector?
;; effective-cfg 容器，持有会话内 /model 切换后的配置。
;; req-sel-chan : chan?
;; 最新请求选择通道。
;;
;; 返回值
;; ----
;; any
;; 处理 extension_command 后返回的 effective-cfg。
;; 派发给扩展命令的 config 含 prepare-request，调用它返回 eff-box
;; 中切换后的 model-id，证明扩展命令复用了会话内当前模型而非默认模型。
;; session_start 和命令共享 get-request-model，读取未应用临时覆盖的最新选择。

(import (scheme base)
  (liii check)
  (liii go)
  (liii path)
  (liii pi ai abort)
  (liii pi ai config runtime)
  (liii pi code core extensions)
  (liii pi code core extension-result)
  (gfcode app interactive worker)
  (gfcode app interactive worker-model)
) ;import

(check-set-mode! 'report-failed)

(let* ((registry (make-extension-registry))
       (abort-ch (make-chan 4))
       (ev-chan (make-chan 16))
       (base-cfg
         (list (cons 'config-dir (path->string (path-temp-dir)))
           (cons 'agent-dir (path->string (path-temp-dir)))
           (cons 'provider "google")
           (cons 'model-id "gemini-3.8-flash")
           (cons 'tools '())
         ) ;list
       ) ;base-cfg
       ;; 会话内 /model 已切到 zai/glm-5：eff-box 持有切换后的配置
       (eff-box (pi-make-effective-cfg-box (pi-cfg-set base-cfg 'model-id "glm-5")))
       (req-sel-chan (make-chan 4))
       (seen-config #f)
       (initial #f)
       (command
         (make-extension-command-def "/model-probe"
           "probe"
           (lambda (args ctx)
             (set! seen-config (cdr (or (assoc 'config ctx) '(#f . #f))))
             ;; 返回 no-files 提前结算，无需真实会话运行
             (make-review-no-files "nothing" #f)
           ) ;lambda
         ) ;make-extension-command-def
       ) ;command
      ) ;
  (pi-on! registry
    'session_start
    (lambda (ev ctx)
      (set! initial ((cdr (assq 'get-request-model (extension-context-extra ctx)))))
    ) ;lambda
  ) ;pi-on!
  (register-command! registry command)
  (set-default-extension-registry! registry)

  (pi-worker-handle-job (list 'extension_command "/model-probe" "")
    '()
    base-cfg
    (vector #f)
    ev-chan
    abort-ch
    #f
    #f
    eff-box
    req-sel-chan
  ) ;pi-worker-handle-job

  ;; 派发给命令的 config 携带 prepare-request（接线正确）
  (check-true (procedure? (pi-cfg-ref seen-config 'prepare-request #f)))
  ;; 调用 prepare-request 返回 eff-box 中切换后的模型，证明扩展命令
  ;; 复用会话内当前选择，而不是 base-cfg 的默认 gemini-3.8-flash
  (let ((eff-cfg ((pi-cfg-ref seen-config 'prepare-request) seen-config)))
    (check (pi-cfg-ref eff-cfg 'model-id) => "glm-5")
  ) ;let

  (check initial => '("google" . "glm-5"))
  (let* ((extra (extension-context-extra (pi-cfg-ref seen-config 'extension-context)))
         (get-model (cdr (assq 'get-request-model extra)))
         (set-chain! (cdr (assq 'set-request-chain! extra)))
         (set-model! (cdr (assq 'set-request-model! extra)))
         (apply-model (pi-cfg-ref seen-config 'extension-apply-chain))
        ) ;
    (set-chain! "best")
    (chan-send! req-sel-chan '("anthropic" "claude-haiku-4-5" "low" #f) 1000)
    (check (get-model) => '("anthropic" . "claude-haiku-4-5"))
    (set-model! initial)
    (let* ((base (pi-effective-cfg-ref eff-box)) (request (apply-model base)))
      (check (pi-cfg-ref request 'provider) => "google")
      (check (pi-cfg-ref request 'model-id) => "glm-5")
      (check (pi-cfg-ref request 'provider-api) => "google-generative-ai")
      (check (get-model) => '("anthropic" . "claude-haiku-4-5"))
      (check (eq? base (pi-effective-cfg-ref eff-box)) => #t)
      (set-model! #f)
      (check (eq? (apply-model base) base) => #t)
    ) ;let*
  ) ;let*
  (pi-abort-reset!)
  (set-default-extension-registry! #f)
) ;let*

(check-report)
