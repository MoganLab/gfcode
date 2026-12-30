;; pi-tui-run-extension-command! 自动切手动后重新审阅
;; 验证自动审阅无 findings 时切到手动、预览选择重新审阅后按原 scope 执行手动审阅。
;;
;; 语法
;; ----
;; 直接运行本测试文件。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 全部断言通过。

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
  (only (liii os) getcwd chdir)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii string)
  (liii tui)
  (liii pi ai message)
  (liii pi ai abort)
  (liii pi code config)
  (liii pi code config user-catalog)
  (liii pi code core session-manager)
  (liii pi code core extensions)
  (liii pi code core extension-result)
  (liii pi code core tools bash)
  (gfcode guard overlay)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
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
      "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"planner\",\"A\"]}"
    ) ;write!
    (write! dir "models/stub/planner.json" "{\"name\":\"planner\"}")
    (write! dir "models/stub/A.json" "{\"name\":\"A\"}")
    (write! dir
      "all-in-one.json"
      "{\"provider\":\"all-in-one\",\"continuous\":false,\"chains\":[{\"id\":\"best\",\"nodes\":[{\"provider\":\"stub\",\"model\":\"planner\"}]}]}"
    ) ;write!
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
    ((acc '()) (ev (chan-try-recv! chan #f)))
    (if ev (loop (cons ev acc) (chan-try-recv! chan #f)) acc)
  ) ;let
) ;define

(let* ((dir (setup-repo!))
       (file (path->string (path-join dir "session.jsonl")))
       (app
         (make-pi-app
           :terminal (make-virtual-terminal :width 120 :height 32)
           :handler  (lambda args #t)
           :provider "stub"
           :model    "A"
           :models
           '(((provider . "stub") (id . "A") (name . "A"))
             ((provider . "all-in-one") (id . "best") (name . "best")))
         ) ;make-pi-app
       ) ;app
       (events (pi-app-event-chan app))
       (ext-ui (make-extension-ui events #f))
       (control (make-chan 16))
       (menu-choices '("重新审阅" "结束审阅"))
       (preview-calls 0)
       (select-calls 0)
       (seen-requests '())
       (host
         (make-extension-context
           :cwd dir
           :extra
           (list
             (cons 'ui
               (lambda (key . args)
                 (case key
                  ((preview) (set! preview-calls (+ preview-calls 1)) #t)
                  ((select
                   ) ;select
                   (let ((c (car menu-choices)))
                     (set! menu-choices (cdr menu-choices))
                     (set! select-calls (+ select-calls 1))
                     c
                   ) ;let
                  ) ;
                  (else #t)
                 ) ;case
               ) ;lambda
             ) ;cons
             (cons 'review-control-chan control)
           ) ;list
         ) ;make-extension-context
       ) ;host
       (reg (make-extension-registry))
       (orig-cwd (getcwd))
       (ev-chan (make-chan 64))
      ) ;
  (pi-load-extension (path->string (path-resolve (path "gfcode/code-review/index.scm")))
    reg
  ) ;pi-load-extension
  (set-default-extension-registry! reg)
  (pi-abort-reset!)
  (chan-try-send! control (cons 'switch #f))
  (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
  (dynamic-wind (lambda () (chdir dir))
    (lambda ()
      (let* ((request
               (lambda (provider eff msgs sp tools emit timeout)
                 (when (string-contains? sp "You are a code reviewer")
                   (set! seen-requests
                     (append seen-requests (list (list sp (object->string msgs))))
                   ) ;set!
                 ) ;when
                 (pi-assistant-message (list (pi-text-block "{\"findings\":[]}"))
                   :stop-reason "stop"
                   :provider    "stub"
                   :model       (pi-cfg-ref eff 'model-id)
                 ) ;pi-assistant-message
               ) ;lambda
             ) ;request
             (base
               (list '(provider . "stub")
                 '(model-id . "A")
                 '(api-key . "stub-key")
                 (cons 'tools '())
                 (cons 'config-dir dir)
                 (cons 'models-store (pi-build-user-catalog dir))
                 (cons 'extension-ui ext-ui)
                 (cons 'extension-context host)
                 (cons 'extension-apply-chain (lambda (cfg parsed) cfg))
                 (cons 'take-extension-initial (lambda args '()))
                 (cons 'extension-trigger-pending? (lambda () #f))
               ) ;list
             ) ;base
            ) ;
        (pi-tui-run-extension-command! (find-extension-command reg "review")
          "--auto code.scm"
          '()
          (pi-cfg-set base 'request-fn request)
          file
          ev-chan
          #f
          #f
        ) ;pi-tui-run-extension-command!
      ) ;let*
    ) ;lambda
    (lambda ()
      (chdir orig-cwd)
      (pi-abort-reset!)
      (set-default-extension-registry! #f)
      (rmtree dir #t)
    ) ;lambda
  ) ;dynamic-wind
  (let ((out-events (drain ev-chan)))
    (check-true
      (null?
        (filter (lambda (ev) (eq? (car ev) 'extension_command_error)) out-events)
      ) ;null?
    ) ;check-true
  ) ;let
  (check (length seen-requests) => 2)
  (check-true (string-contains? (cadar seen-requests) "code.scm"))
  (check-true (string-contains? (cadadr seen-requests) "code.scm"))
  (check preview-calls => 2)
  (check select-calls => 2)
  (check (null? menu-choices) => #t)
) ;let*

(check-report)
