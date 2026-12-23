;; run-code-review-auto
;; /review --auto 自动修复闭环集成测试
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
;;
;; - 只读审查在 guard 只读叠加层内运行并使用默认 best 模型；
;; - 自动修复退出只读叠加层、使用原模型执行，完成后自动复审并恢复原模型；
;; - 持续存在 CRITICAL/HIGH 时最多执行 5 次修复和第 6 次复审后停止。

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

(define (min a b)
  (if (< a b) a b)
) ;define

(define (make-request-fn records-box review-index-box review-answers)
  (lambda (provider eff msgs sp tools emit timeout)
    (let* ((m (pi-cfg-ref eff 'model-id))
           (sys-text (if (string? sp) sp (object->string sp)))
           (is-review? (string-contains? sys-text "You are a code reviewer"))
           (readonly? (and (member "block.edit.inside-workspace" (sh-guard-overlay-rule-ids)) #t)
           ) ;readonly?
           (idx (vector-ref review-index-box 0))
          ) ;
      (if is-review?
        (let ((ans (list-ref review-answers (min idx (- (length review-answers) 1)))))
          (vector-set! review-index-box 0 (+ idx 1))
          (vector-set! records-box
            0
            (append (vector-ref records-box 0) (list (list 'review m readonly?)))
          ) ;vector-set!
          (pi-assistant-message (list (pi-text-block (json-answer ans)))
            :stop-reason "stop"
            :provider    "stub"
            :model       m
          ) ;pi-assistant-message
        ) ;let
        (begin
          (vector-set! records-box
            0
            (append (vector-ref records-box 0) (list (list 'fix m readonly?)))
          ) ;vector-set!
          (pi-assistant-message (list (pi-text-block "fixed"))
            :stop-reason "stop"
            :provider    "stub"
            :model       m
          ) ;pi-assistant-message
        ) ;begin
      ) ;if
    ) ;let*
  ) ;lambda
) ;define

(define (run-auto-case review-answers)
  (let ((dir (setup-repo!)))
    (let* ((file (path->string (path-join dir "session.jsonl")))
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
           (ui (make-extension-ui events #f))
           (base (list '(provider . "stub")
                   '(model-id . "A")
                   '(api-key . "stub-key")
                   (cons 'tools '())
                   (cons 'config-dir dir)
                   (cons 'models-store (pi-build-user-catalog dir))
                   (cons 'extension-ui ui)
                 ) ;list
           ) ;base
           (box (pi-make-effective-cfg-box base))
           (reg (make-extension-registry))
           (records-box (vector '()))
           (review-index-box (vector 0))
           (orig-cwd (getcwd))
          ) ;
      (pi-load-extension (path->string (path-resolve (path "gfcode/code-review/index.scm")))
        reg
      ) ;pi-load-extension
      (set-default-extension-registry! reg)
      (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
      (dynamic-wind (lambda () (chdir dir))
        (lambda ()
          (let* ((request (make-request-fn records-box review-index-box review-answers))
                 (cfg (pi-cfg-set base 'request-fn request))
                 (res ((extension-command-def-handler (find-extension-command reg "review"))
                       "--auto"
                       (list (cons 'config cfg))
                      ) ;
                 ) ;res
                 (runner (review-auto-request-runner res))
                 (fake-emit (lambda args #f))
                ) ;
            (runner file fake-emit (lambda (kind payload) #f))
          ) ;let*
        ) ;lambda
        (lambda ()
          (chdir orig-cwd)
          (pi-abort-reset!)
          (set-default-extension-registry! #f)
          (rmtree dir #t)
        ) ;lambda
      ) ;dynamic-wind
      (list (vector-ref records-box 0)
        (vector-ref review-index-box 0)
        (read-session-history file)
      ) ;list
    ) ;let*
  ) ;let
) ;define

(let ((res (run-auto-case '("HIGH" "MEDIUM"))))
  (check (car res) => '((review "planner" #t)
                        (fix "A" #f)
                        (review "planner" #t)))
  (check (cadr res) => 2)
) ;let

(let* ((res (run-auto-case '("HIGH")))
       (records (car res))
       (reviews
         (filter (lambda (r) (eq? (car r) 'review)) records)
       ) ;reviews
       (fixes
         (filter (lambda (r) (eq? (car r) 'fix)) records)
       ) ;fixes
      ) ;
  (check (length reviews) => 6)
  (check (length fixes) => 5)
  (check (car (last records)) => 'review)
  (check-true (every (lambda (r) (caddr r)) reviews))
  (check-true
    (every (lambda (r) (not (caddr r))) fixes)
  ) ;check-true
) ;let*

;; 3. 经真实 worker 命令分发器运行：发送审查报告事件并结算，不进入交互预览
(let ((dir (setup-repo!)))
  (let* ((file (path->string (path-join dir "worker.jsonl")))
         (reg (make-extension-registry))
         (ev-chan (make-chan 64))
         (records-box (vector '()))
         (review-index-box (vector 0))
         (orig-cwd (getcwd))
        ) ;
    (pi-load-extension (path->string (path-resolve (path "gfcode/code-review/index.scm")))
      reg
    ) ;pi-load-extension
    (set-default-extension-registry! reg)
    (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
    (dynamic-wind (lambda () (chdir dir))
      (lambda ()
        (let* ((request (make-request-fn records-box review-index-box '("HIGH"
                                                                        "{}")))
               (cfg (list '(provider . "stub")
                      '(model-id . "A")
                      '(api-key . "stub-key")
                      (cons 'tools '())
                      (cons 'config-dir dir)
                      (cons 'request-fn request)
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
        ) ;let*
      ) ;lambda
      (lambda ()
        (chdir orig-cwd)
        (pi-abort-reset!)
        (set-default-extension-registry! #f)
        (rmtree dir #t)
      ) ;lambda
    ) ;dynamic-wind
    (let ((out-events (list)))
      (let drain
        ((ev (chan-try-recv! ev-chan #f)))
        (when ev
          (set! out-events (append out-events (list ev)))
          (drain (chan-try-recv! ev-chan #f))
        ) ;when
      ) ;let
      (check (vector-ref review-index-box 0) => 2)
      (check-true (pair? (assq 'extension_command_report out-events)))
      (check (assq 'agent_settled (reverse out-events)) => '(agent_settled #f))
    ) ;let
  ) ;let*
) ;let

;; 4. worker --no-session：auto-review 的修复轮次不得创建会话文件
(let ((dir (setup-repo!)))
  (let* ((reg (make-extension-registry))
         (ev-chan (make-chan 64))
         (records-box (vector '()))
         (review-index-box (vector 0))
         (orig-cwd (getcwd))
        ) ;
    (pi-load-extension (path->string (path-resolve (path "gfcode/code-review/index.scm")))
      reg
    ) ;pi-load-extension
    (set-default-extension-registry! reg)
    (dynamic-wind (lambda () (chdir dir))
      (lambda ()
        (let* ((request (make-request-fn records-box review-index-box '("HIGH"
                                                                        "{}")))
               (cfg (list '(provider . "stub")
                      '(model-id . "A")
                      '(api-key . "stub-key")
                      (cons 'tools '())
                      (cons 'config-dir dir)
                      (cons 'request-fn request)
                      (cons 'extension-context #f)
                    ) ;list
               ) ;cfg
              ) ;
          (pi-tui-run-extension-command! (find-extension-command reg "review")
            "--auto"
            '((no-session . #t))
            cfg
            #f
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
      ) ;lambda
    ) ;dynamic-wind
    (let ((out-events (list)))
      (let drain
        ((ev (chan-try-recv! ev-chan #f)))
        (when ev
          (set! out-events (append out-events (list ev)))
          (drain (chan-try-recv! ev-chan #f))
        ) ;when
      ) ;let
      (check (vector-ref review-index-box 0) => 2)
      (check-true (pair? (assq 'extension_command_report out-events)))
      (check (assq 'agent_settled (reverse out-events)) => '(agent_settled #f))
      ;; 修复轮次确实执行过（无 no-session 时不应跳过）
      (check-true
        (pair?
          (filter (lambda (r) (eq? (car r) 'fix)) (vector-ref records-box 0))
        ) ;pair?
      ) ;check-true
      ;; 修复轮次与审查轮次均不得写入任何会话 jsonl 文件
      (check (path-rglob dir "*.jsonl") => '())
    ) ;let
    (rmtree dir #t)
  ) ;let*
) ;let

;; 5. 运行期 auto→manual：控制通道预置 (switch . #f)，第 1 轮审查产出
;; CRITICAL 后 decide 经 %maybe-switch-to-manual 排空通道得 'manual，
;; 调用 %present 传入该快照 target（不再重复排空）展示人工预览并停止
;; 自动循环：预览打开、修复未执行。
(let ((dir (setup-repo!)))
  (let* ((file (path->string (path-join dir "session.jsonl")))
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
         (preview-opened 0)
         (sent-fix 0)
         (host
           (make-extension-context
             :cwd dir
             :extra
             (list
               (cons 'ui
                 (lambda (key . args)
                   (case key
                    ((preview) (set! preview-opened (+ preview-opened 1)) #f)
                    ((select) #f)
                    (else #t)
                   ) ;case
                 ) ;lambda
               ) ;cons
               (cons 'send-user-message!
                 (lambda (prompt . rest)
                   (when (string-contains? prompt "CRITICAL")
                     (set! sent-fix (+ sent-fix 1))
                   ) ;when
                   #t
                 ) ;lambda
               ) ;cons
               (cons 'review-control-chan control)
             ) ;list
           ) ;make-extension-context
         ) ;host
         (reg (make-extension-registry))
         (records-box (vector '()))
         (review-index-box (vector 0))
         (orig-cwd (getcwd))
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
        (let* ((request (make-request-fn records-box review-index-box '("CRITICAL")))
               (base (list '(provider . "stub")
                       '(model-id . "A")
                       '(api-key . "stub-key")
                       (cons 'tools '())
                       (cons 'config-dir dir)
                       (cons 'models-store (pi-build-user-catalog dir))
                       (cons 'extension-ui ext-ui)
                     ) ;list
               ) ;base
               (cfg (pi-cfg-set base 'request-fn request))
               (res ((extension-command-def-handler (find-extension-command reg "review"))
                     "--auto"
                     (list (cons 'config cfg) (cons 'extension-context host))
                    ) ;
               ) ;res
               (runner (review-auto-request-runner res))
               (fake-emit (lambda args #f))
               (rc (runner file fake-emit (lambda (kind payload) #f)))
              ) ;
          (check rc => 0)
          ;; 第 1 轮审查后切到手动，未进入修复
          (check (vector-ref review-index-box 0) => 1)
          (check-true
            (null?
              (filter (lambda (r) (eq? (car r) 'fix)) (vector-ref records-box 0))
            ) ;null?
          ) ;check-true
          ;; 预览打开、修复提示词未自动发送
          (check preview-opened => 1)
          (check sent-fix => 0)
        ) ;let*
      ) ;lambda
      (lambda ()
        (chdir orig-cwd)
        (pi-abort-reset!)
        (set-default-extension-registry! #f)
        (rmtree dir #t)
      ) ;lambda
    ) ;dynamic-wind
  ) ;let*
) ;let

(check-report)
