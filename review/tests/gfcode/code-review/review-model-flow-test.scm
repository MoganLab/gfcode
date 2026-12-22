;; review 默认模型与生命周期恢复集成测试
;; 在真实 worker 任务与 TUI 应用状态下验证：
;; - 同步执行 worker 时直接关闭审查预览，模型切换和状态更新仍通过真实 UI 事件传递。
;; - /review 默认请求 all-in-one/best，页脚显示 best，退出恢复进入前模型。
;; - review 中 /model 手动切换后，后续 review 请求使用所选模型，退出仍恢复原模型。
;; - 主审查与 fallback 共用同一生命周期，恢复发生在后续普通请求之前。
;; - 中止以及最后一次请求后换模都能恢复原模型，会话投影保持原模型。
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
;; 全部断言通过。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../guard" "../question")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii go)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii string)
  (liii tui)
  (only (liii tui component) component-render)
  (liii pi ai message)
  (liii pi ai abort)
  (liii pi ai config runtime)
  (liii pi code config)
  (liii pi code config user-catalog)
  (liii pi code session-state)
  (liii pi code core session-manager)
  (liii pi code core extensions)
  (liii pi code all-in-one state)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (only (gfcode app interactive state) pi-app-request-selection-chan)
  (gfcode app interactive worker)
  (gfcode app interactive worker-model)
) ;import

(check-set-mode! 'report-failed)

(define (write! dir name text)
  (path-write-text (path-join dir name) text)
) ;define

(define (setup-dir! with-best?)
  (let ((dir (path->string (path-join (path-temp-dir) (uuid4)))))
    (path-mkdir (path-join dir "models" "stub") :parents #t)
    (path-mkdir (path-join dir "models" "other") :parents #t)
    (write! dir "models/providers.json" "[\"stub\",\"other\"]")
    (write! dir
      "auth.json"
      "{\"stub\":{\"type\":\"api_key\",\"key\":\"stub-key\"},\"other\":{\"type\":\"api_key\",\"key\":\"other-key\"}}"
    ) ;write!
    (write! dir
      "models/stub.json"
      "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"planner\",\"A\"]}"
    ) ;write!
    (write! dir "models/stub/A.json" "{\"name\":\"A\"}")
    (write! dir "models/stub/planner.json" "{\"name\":\"planner\"}")
    (write! dir
      "models/other.json"
      "{\"api\":\"anthropic-messages\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"B\"]}"
    ) ;write!
    (write! dir "models/other/B.json" "{\"name\":\"B\"}")
    (write! dir "review-file.scm" "(define x 1)\n")
    (when with-best?
      (write! dir
        "all-in-one.json"
        "{\"provider\":\"all-in-one\",\"continuous\":false,\"chains\":[{\"id\":\"best\",\"nodes\":[{\"provider\":\"stub\",\"model\":\"planner\"}]}]}"
      ) ;write!
    ) ;when
    dir
  ) ;let
) ;define

(define (make-harness dir)
  (let* ((file
           (path->string (path-join dir (string-append (uuid4) ".jsonl")))
         ) ;file
         (app
           (make-pi-app
             :terminal (make-virtual-terminal :width 120 :height 32)
             :handler  (lambda args #t)
             :provider "stub"
             :model    "A"
             :models
             '(((provider . "stub") (id . "A") (name . "A") (reasoning . #t))
               ((provider . "other") (id . "B") (name . "B") (reasoning . #t))
               ((provider . "all-in-one") (id . "best") (name . "best")))
           ) ;make-pi-app
         ) ;app
         (events (pi-app-event-chan app))
         (ui
           (cons (cons 'preview (lambda (title lines) #f)) (make-extension-ui events #f))
         ) ;ui
         (base (list '(provider . "stub")
                 '(model-id . "A")
                 '(api-key . "stub-key")
                 (cons 'tools '())
                 (cons 'config-dir (path dir))
                 (cons 'models-store (pi-build-user-catalog dir))
                 (cons 'extension-ui ui)
               ) ;list
         ) ;base
         (box (pi-make-effective-cfg-box base))
         (reg (make-extension-registry))
         (h (list (cons 'app app)
              (cons 'file file)
              (cons 'dir dir)
              (cons 'seen '())
              (cons 'hook #f)
              (cons 'mode #f)
              (cons 'steering (make-chan 16))
              (cons 'cfg base)
              (cons 'box box)
            ) ;list
         ) ;h
        ) ;
    (pi-load-extension (path->string (path-resolve (path "gfcode/code-review/index.scm")))
      reg
    ) ;pi-load-extension
    (set-default-extension-registry! reg)
    (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
    h
  ) ;let*
) ;define

(define (%ref h key)
  (cdr (assq key h))
) ;define

(define (%set! h key val)
  (set-cdr! (assq key h) val)
) ;define

(define (app-of h)
  (%ref h 'app)
) ;define

(define (footer-text h)
  (pi-app-poll-events! (app-of h))
  (cadr (component-render (pi-app-footer (app-of h)) 120))
) ;define

(define (job! h job)
  (let* ((app (app-of h))
         (box (%ref h 'box))
         (parsed '((no-skills . #t) (no-auto-compact . #t)))
         (events (pi-app-event-chan app))
         (steering (%ref h 'steering))
         (request
           (lambda (provider eff msgs sp tools emit timeout)
             (let ((p (pi-cfg-ref eff 'provider))
                   (m (pi-cfg-ref eff 'model-id))
                   (rounds (+ 1 (length (%ref h 'seen))))
                  ) ;
               (%set! h
                 'seen
                 (append (%ref h 'seen)
                   (list (list p m (pi-cfg-ref eff 'api-key) (pi-cfg-ref eff 'provider-api)))
                 ) ;append
               ) ;%set!
               (let ((fn (%ref h 'hook)))
                 (when fn
                   (fn rounds p m eff)
                 ) ;when
               ) ;let
               (cond
                ((equal? (%ref h 'mode) 'tool)
                 (%set! h 'mode 'stop)
                 (pi-assistant-message
                   (list
                     (list (cons 'type "toolCall")
                       (cons 'id "call_1")
                       (cons 'name "read")
                       (cons 'arguments (list (cons 'path "a")))
                     ) ;list
                   ) ;list
                   :stop-reason "toolUse"
                   :provider    p
                   :model       m
                   :usage       '((input . 1) (output . 1) (total . 2))
                 ) ;pi-assistant-message
                ) ;
                ((equal? (%ref h 'mode) 'length)
                 (pi-assistant-message (list (pi-text-block "truncated"))
                   :stop-reason "length"
                   :provider    p
                   :model       m
                 ) ;pi-assistant-message
                ) ;
                (else (pi-assistant-message (list (pi-text-block "{\"findings\":[]}"))
                        :provider p
                        :model    m
                      ) ;pi-assistant-message
                ) ;else
               ) ;cond
             ) ;let
           ) ;lambda
         ) ;request
         (cfg (pi-cfg-set (%ref h 'cfg) 'request-fn request))
         (next (pi-worker-handle-job job
                 parsed
                 cfg
                 (vector (%ref h 'file))
                 events
                 (pi-app-abort-chan app)
                 steering
                 #f
                 box
                 (pi-app-request-selection-chan app)
               ) ;pi-worker-handle-job
         ) ;next
        ) ;
    (%set! h 'cfg next)
    (pi-app-poll-events! app)
  ) ;let*
) ;define

(define (submit! h command)
  (pi-app-submit! (app-of h) command)
  (job! h (chan-try-recv! (pi-app-jobs-chan (app-of h)) #f))
) ;define

(define (ordinary! h text)
  (job! h (%pi-app-job-payload (app-of h) text))
) ;define

(define (pairs h)
  (map (lambda (x) (list (car x) (cadr x))) (%ref h 'seen))
) ;define

(define (switch! h target)
  (pi-app-submit! (app-of h) (string-append "/model " target))
  (pi-app-poll-events! (app-of h))
) ;define

(define (cleanup! h)
  (pi-abort-reset!)
  (set-default-extension-registry! #f)
  (rmtree (%ref h 'dir) #t)
) ;define

(define (exercise-normal)
  (let ((h (make-harness (setup-dir! #t))))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (ordinary! h "hello")
        (%set! h
          'hook
          (lambda (n p m cfg)
            (when (equal? m "planner")
              (check (string-contains? (footer-text h) "all-in-one/best") => #t)
            ) ;when
          ) ;lambda
        ) ;%set!
        (submit! h "/review review-file.scm")
        (check (pairs h) => '(("stub" "A") ("stub" "planner")))
        (check (string-contains? (footer-text h) "(stub) A") => #t)
        (%set! h 'seen '())
        (%set! h 'hook #f)
        (ordinary! h "after review")
        (check (pairs h) => '(("stub" "A")))
        (let ((st (pi-session-state-of (%ref h 'file))))
          (check (and st (cdr (assq 'model st)))
            =>
            '((provider . "stub") (modelId . "A"))
          ) ;check
        ) ;let
      ) ;lambda
      (lambda () (cleanup! h))
    ) ;dynamic-wind
  ) ;let
) ;define

(define (exercise-switch-and-last-moment)
  (let ((h (make-harness (setup-dir! #t))))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (%set! h 'mode 'tool)
        (%set! h 'hook (lambda (n p m cfg) (when (= n 1) (switch! h "other/B"))))
        (submit! h "/review review-file.scm")
        (check (pairs h) => '(("stub" "planner") ("other" "B")))
        (check (string-contains? (footer-text h) "(stub) A") => #t)
        (check (pi-app-provider (app-of h)) => "stub")
        (check (pi-app-model (app-of h)) => "A")
        (%set! h 'hook #f)
        (%set! h 'seen '())
        (ordinary! h "after review")
        (check (pairs h) => '(("stub" "A")))
        (check (pi-cfg-ref (pi-effective-cfg-ref (%ref h 'box)) 'api-key) => "stub-key")
        (check (pi-cfg-ref (pi-effective-cfg-ref (%ref h 'box)) 'provider-api)
          =>
          "openai-completions"
        ) ;check
        (let ((st (pi-session-state-of (%ref h 'file))))
          (check (and st (cdr (assq 'model st)))
            =>
            '((provider . "stub") (modelId . "A"))
          ) ;check
        ) ;let
        (%set! h 'seen '())
        (%set! h
          'hook
          (lambda (n p m cfg)
            (when (equal? m "planner")
              (%set! h 'hook #f)
              (pi-app-submit! (app-of h) "/model other/B")
            ) ;when
          ) ;lambda
        ) ;%set!
        (submit! h "/review review-file.scm")
        (check (string-contains? (footer-text h) "(stub) A") => #t)
        (%set! h 'seen '())
        (ordinary! h "after late switch")
        (check (pairs h) => '(("stub" "A")))
      ) ;lambda
      (lambda () (cleanup! h))
    ) ;dynamic-wind
  ) ;let
) ;define

(define (exercise-fallback-and-manual)
  (let ((h (make-harness (setup-dir! #t))))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (%set! h 'mode 'length)
        (submit! h "/review review-file.scm")
        (check (map cadr (pairs h)) => '("planner" "planner"))
        (check (string-contains? (footer-text h) "(stub) A") => #t)
        (%set! h 'seen '())
        (%set! h 'mode 'tool)
        (%set! h 'hook (lambda (n p m cfg) (when (= n 1) (switch! h "other/B"))))
        (submit! h "/review review-file.scm")
        (let ((ps (pairs h)))
          (check (map cadr ps) => '("planner" "B"))
        ) ;let
        (check (string-contains? (footer-text h) "(stub) A") => #t)
      ) ;lambda
      (lambda () (cleanup! h))
    ) ;dynamic-wind
  ) ;let
) ;define

(define (exercise-error-and-no-files)
  (let ((h (make-harness (setup-dir! #t))))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (%set! h
          'hook
          (lambda (n p m cfg) (error 'review-test-boom "provider exploded"))
        ) ;%set!
        (submit! h "/review review-file.scm")
        (check (string-contains? (footer-text h) "(stub) A") => #t)
        (%set! h 'hook #f)
        (%set! h 'seen '())
        (submit! h "/review nonexistent-dir-does-not-exist-xyz/file.scm")
        (submit! h "/review --bad")
        (check (string-contains? (footer-text h) "(stub) A") => #t)
      ) ;lambda
      (lambda () (cleanup! h))
    ) ;dynamic-wind
  ) ;let
) ;define

(define (exercise-abort-and-missing)
  (let ((h (make-harness (setup-dir! #t))))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (%set! h
          'hook
          (lambda (n p m cfg) (chan-send! (pi-app-abort-chan (app-of h)) 'abort 0))
        ) ;%set!
        (submit! h "/review review-file.scm")
        (pi-abort-reset!)
        (check (string-contains? (footer-text h) "(stub) A") => #t)
        (%set! h 'hook #f)
        (%set! h 'seen '())
        (ordinary! h "after abort")
        (check (pairs h) => '(("stub" "A")))
      ) ;lambda
      (lambda () (cleanup! h))
    ) ;dynamic-wind
  ) ;let
  (let ((h (make-harness (setup-dir! #f))))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (submit! h "/review review-file.scm")
        (check (pairs h) => '(("stub" "A")))
        (check (string-contains? (footer-text h) "(stub) A") => #t)
      ) ;lambda
      (lambda () (cleanup! h))
    ) ;dynamic-wind
  ) ;let
) ;define

(exercise-normal)
(exercise-switch-and-last-moment)
(exercise-fallback-and-manual)
(exercise-abort-and-missing)
(exercise-error-and-no-files)

(check-report)
