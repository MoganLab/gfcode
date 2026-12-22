;; pi-tui-run-extension-command! auto-review 中间错误不提前结算
;; /review --auto 的只读审查请求失败（stopReason=error）时，旧实现经
;; make-tui-emit 投递普通 error 事件，应用据此调用 pi-queue-finish-task!
;; 提前结束任务队列，而审查仍在重试/修复中。改为 extension-error? 模式
;; 后，错误转为 extension_command_error（不结算），任务仅在整条命令
;; 结算时由 agent_settled 释放一次。
;;
;; 语法
;; ----
;; 直接运行测试文件。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 所有断言通过，退出码为 0。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../guard" "../question")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii list)
  (liii go)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii string)
  (only (liii os) getcwd chdir)
  (liii pi ai message)
  (liii pi ai abort)
  (liii pi code config)
  (liii pi code core extensions)
  (liii pi code core session-manager)
  (liii pi code core extension-result)
  (liii pi code core tools bash)
  (gfcode guard overlay)
  (gfcode app interactive worker-extension-command)
) ;import

(check-set-mode! 'report-failed)

(define (write! dir name text)
  (path-write-text (path-join dir name) text)
) ;define

(define (run-git! dir args)
  (pi-execute-bash (list (cons "command" (string-append "cd \"" dir "\" && git " args)))
    :timeout 30
  ) ;pi-execute-bash
) ;define

(define (setup-repo!)
  (let ((dir (path->string (path-join (path-temp-dir) (uuid4)))))
    (path-mkdir (path-join dir "models" "stub") :parents #t)
    (write! dir "models/providers.json" "[\"stub\"]")
    (write! dir
      "auth.json"
      "{\"stub\":{\"type\":\"api_key\",\"key\":\"stub-key\"}}"
    ) ;write!
    (write! dir
      "models/stub.json"
      "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"A\"]}"
    ) ;write!
    (write! dir "models/stub/A.json" "{\"name\":\"A\"}")
    (write! dir "code.scm" "(define value 1)\n")
    (run-git! dir
      "init -b main && git config user.email a@b && git config user.name test"
    ) ;run-git!
    (run-git! dir "add code.scm && git commit -m base")
    (write! dir "code.scm" "(define value 2)\n")
    dir
  ) ;let
) ;define

(define (drain chan)
  (let loop
    ((acc '()))
    (let ((ev (chan-try-recv! chan #f)))
      (if ev (loop (cons ev acc)) (reverse acc))
    ) ;let
  ) ;let
) ;define

;; 审查请求直接返回 stopReason=error 的助手消息，模拟 provider 失败
(let ((dir (setup-repo!)))
  (let* ((file (path->string (path-join dir "session.jsonl")))
         (reg (make-extension-registry))
         (ev-chan (make-chan 64))
         (orig-cwd (getcwd))
         (request-fn (lambda (provider eff msgs sp tools emit timeout)
                       (pi-assistant-message '()
                         :stop-reason   "error"
                         :error-message "HTTP 400 bad request"
                       ) ;pi-assistant-message
                     ) ;lambda
         ) ;request-fn
        ) ;
    (pi-load-extension (path->string (path-resolve (path "gfcode/code-review/index.scm")))
      reg
    ) ;pi-load-extension
    (set-default-extension-registry! reg)
    (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
    (dynamic-wind (lambda () (chdir dir))
      (lambda ()
        (let ((cfg (list '(provider . "stub")
                     '(model-id . "A")
                     '(api-key . "stub-key")
                     (cons 'tools '())
                     (cons 'config-dir dir)
                     (cons 'request-fn request-fn)
                     (cons 'extension-context #f)
                   ) ;list
              ) ;cfg
             ) ;
          (pi-tui-run-extension-command! (find-extension-command reg "review")
            "--auto"
            '()
            cfg
            file
            ev-chan
            #f
            #f
          ) ;pi-tui-run-extension-command!
        ) ;let
      ) ;lambda
      (lambda ()
        (chdir orig-cwd)
        (pi-abort-reset!)
        (set-default-extension-registry! #f)
      ) ;lambda
    ) ;dynamic-wind
    (let ((events (drain ev-chan)))
      ;; 中间模型失败不得投递普通 error 事件（应用会据此提前结算任务）
      (check (assq 'error events) => #f)
      ;; 改投 extension_command_error，仅上屏不结算
      (check-true
        (pair?
          (filter (lambda (ev) (eq? (car ev) 'extension_command_error)) events)
        ) ;pair?
      ) ;check-true
      ;; 整条命令只结算一次：恰好一个 agent_settled
      (check
        (length
          (filter (lambda (ev) (eq? (car ev) 'agent_settled)) events)
        ) ;length
        =>
        1
      ) ;check
    ) ;let
    (rmtree dir #t)
  ) ;let*
) ;let

(check-report)
