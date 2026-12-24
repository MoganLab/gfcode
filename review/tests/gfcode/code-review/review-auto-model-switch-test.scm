;; review --auto 手动切换模型跨轮保持与一次性恢复集成测试
;; 验证 /review --auto 审查轮中手动 /model 选模后，修复轮与后续审查轮均使用所选模型，
;; 轮末不再回弹到进入前模型；整条命令结束时恢复进入前模型，且保持审查轮只读。
;;
;; 语法
;; ----
;; 运行本测试文件。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 全部断言通过，退出码为 0。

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
  (only (liii tui component) component-render)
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
  (gfcode app interactive worker)
  (gfcode app interactive worker-model)
  (only (gfcode app interactive state) pi-app-request-selection-chan)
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
    (write! dir "models/stub/A.json" "{\"name\":\"A\"}")
    (write! dir "models/stub/planner.json" "{\"name\":\"planner\"}")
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

(define (json-answer sev)
  (string-append "{\"findings\":[{\"severity\":\""
    sev
    "\",\"file\":\"code.scm\",\"line\":1,\"category\":\"bug\",\"message\":\"issue\"}]}"
  ) ;string-append
) ;define


(define (drain-events chan)
  (let loop
    ((acc '()))
    (let ((ev (chan-try-recv! chan #f)))
      (if ev (loop (cons ev acc)) (reverse acc))
    ) ;let
  ) ;let
) ;define

(define (exercise-auto-manual-model-switch)
  (let* ((dir (setup-repo!))
         (other-dir (path-join dir "models" "other"))
         (orig-cwd (getcwd))
         (file (path->string (path-join dir "auto-switch.jsonl")))
         (app #f)
         (events #f)
         (ui #f)
         (base #f)
         (box #f)
         (steering (make-chan 16))
         (reg (make-extension-registry))
         (records '())
         (cfg #f)
        ) ;
    (path-mkdir other-dir :parents #t)
    (path-write-text (path-join dir "models" "providers.json")
      "[\"stub\",\"other\"]"
    ) ;path-write-text
    (path-write-text (path-join dir "models" "other.json")
      "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"B\"]}"
    ) ;path-write-text
    (path-write-text (path-join other-dir "B.json") "{\"name\":\"B\"}")
    (path-write-text (path-join dir "auth.json")
      "{\"stub\":{\"type\":\"api_key\",\"key\":\"stub-key\"},\"other\":{\"type\":\"api_key\",\"key\":\"other-key\"}}"
    ) ;path-write-text
    (set! app
      (make-pi-app
        :terminal (make-virtual-terminal :width 120 :height 32)
        :handler  (lambda args #t)
        :provider "stub"
        :model    "A"
        :models
        '(((provider . "stub") (id . "A") (name . "A"))
          ((provider . "other") (id . "B") (name . "B"))
          ((provider . "all-in-one") (id . "best") (name . "best")))
      ) ;make-pi-app
    ) ;set!
    (set! events (pi-app-event-chan app))
    (set! ui
      (cons (cons 'preview (lambda (title lines) #f)) (make-extension-ui events #f))
    ) ;set!
    (set! base
      (list '(provider . "stub")
        '(model-id . "A")
        '(api-key . "stub-key")
        (cons 'tools '("read"))
        (cons 'config-dir dir)
        (cons 'models-store (pi-build-user-catalog dir))
        (cons 'extension-ui ui)
      ) ;list
    ) ;set!
    (set! box (pi-make-effective-cfg-box base))
    (set! cfg base)
    (pi-load-extension (path->string (path-resolve (path "gfcode/code-review/index.scm")))
      reg
    ) ;pi-load-extension
    (set-default-extension-registry! reg)
    (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
    (letrec ((request
               (lambda (provider eff msgs sp tools emit timeout)
                 (let* ((m (pi-cfg-ref eff 'model-id))
                        (sys-text (if (string? sp) sp (object->string sp)))
                        (is-review? (string-contains? sys-text "You are a code reviewer"))
                        (reviews
                          (filter (lambda (r) (eq? (car r) 'review)) records)
                        ) ;reviews
                       ) ;
                   (set! records
                     (append records
                       (list
                         (if is-review?
                           (list 'review
                             m
                             (and (member "block.edit.inside-workspace" (sh-guard-overlay-rule-ids)) #t)
                           ) ;list
                           (list 'fix m #f)
                         ) ;if
                       ) ;list
                     ) ;append
                   ) ;set!
                   (pi-app-poll-events! app)
                   (cond
                    ((and is-review? (= (length reviews) 0)) (pi-app-submit! app "/model other/B"))
                    ((and is-review? (= (length reviews) 1)) (check (pi-app-model app) => "B"))
                   ) ;cond
                   (pi-assistant-message
                     (list
                       (pi-text-block (if is-review?
                                        (if (null? reviews) (json-answer "HIGH") "{\"findings\":[]}")
                                        "fixed"
                                      ) ;if
                       ) ;pi-text-block
                     ) ;list
                     :stop-reason "stop"
                     :provider    "stub"
                     :model       m
                   ) ;pi-assistant-message
                 ) ;let*
               ) ;lambda
             ) ;request
             (run-job
               (lambda (job)
                 (set! cfg
                   (pi-worker-handle-job job
                     '((no-skills . #t) (no-auto-compact . #t))
                     (pi-cfg-set cfg 'request-fn request)
                     (vector file)
                     events
                     (pi-app-abort-chan app)
                     steering
                     #f
                     box
                     (pi-app-request-selection-chan app)
                   ) ;pi-worker-handle-job
                 ) ;set!
                 (pi-app-poll-events! app)
               ) ;lambda
             ) ;run-job
            ) ;
      (dynamic-wind (lambda () (chdir dir))
        (lambda ()
          (pi-app-submit! app "/review --auto")
          (run-job (chan-try-recv! (pi-app-jobs-chan app) #f))
        ) ;lambda
        (lambda ()
          (chdir orig-cwd)
          (pi-abort-reset!)
          (set-default-extension-registry! #f)
          (rmtree dir #t)
        ) ;lambda
      ) ;dynamic-wind
    ) ;letrec
    (let* ((evs (drain-events events))
           (restores
             (filter (lambda (e) (eq? (car e) 'model_restored)) evs)
           ) ;restores
           (reviews
             (filter (lambda (r) (eq? (car r) 'review)) records)
           ) ;reviews
           (fixes
             (filter (lambda (r) (eq? (car r) 'fix)) records)
           ) ;fixes
          ) ;
      (check reviews => '((review "planner" #t) (review "B" #t)))
      (check (map cadr fixes) => '("B"))
      (check (pi-app-model app) => "A")
      (check (pi-cfg-ref (pi-effective-cfg-ref box) 'model-id) => "A")
      (check (pi-app-provider app) => "stub")
    ) ;let*
  ) ;let*
) ;define

(exercise-auto-manual-model-switch)

(check-report)
