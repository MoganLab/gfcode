;; execution-model-switch
;; 多轮普通对话后进入 /plan，规划确认后执行，执行中手动 /model 切换并续轮。
;; 覆盖 fast 已配置与未配置两种情况：执行默认走 fast（无 fast 回退规划前模型），
;; 执行中手动选模后页脚、下一次请求与自动续轮都使用所选模型，不再被阶段默认覆盖。
;;
;; 语法
;; ----
;; (exercise fast?)
;;
;; 参数
;; ----
;; fast? 决定 fast 链是否包含节点。
;;
;; 返回值
;; ----
;; 未配置 fast 时执行首轮与续轮均用进入规划前的 A，手动选 B 后续请求与续轮均为 B。
;; 配置 fast 时执行首轮用 executor，手动选 B 后续请求与续轮均为 B。
(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii json)
  (liii list)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii string)
  (liii tui)
  (liii tui component)
  (liii pi ai message)
  (liii pi agent queue)
  (liii pi ai config runtime)
  (liii pi code config user-catalog)
  (liii pi code core compaction session)
  (liii pi code core session-manager)
  (liii pi code modes flow)
  (liii pi code core extensions)
  (liii pi code session-state)
  (liii pi code all-in-one state)
  (gfcode app interactive app)
  (gfcode app interactive app-model)
  (gfcode app interactive extension-ui)
  (only (gfcode app interactive state) pi-app-request-selection-chan)
  (gfcode app interactive worker)
  (gfcode app interactive worker-model)
) ;import
(check-set-mode! 'report-failed)

(define dir (path->string (path-join (path-temp-dir) (uuid4))))

(define (write! name text)
  (path-write-text (path->string (path-join dir name)) text)
) ;define

(define (setup)
  (path-mkdir (path-join dir "models" "stub") :parents #t)
  (path-mkdir (path-join dir "models" "other") :parents #t)
  (write! "models/providers.json" "[\"stub\",\"other\"]")
  (write! "auth.json"
    "{\"stub\":{\"type\":\"api_key\",\"key\":\"test\"},\"other\":{\"type\":\"api_key\",\"key\":\"other-test\"}}"
  ) ;write!
  (write! "models/stub.json"
    "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"planner\",\"executor\",\"A\",\"B\"]}"
  ) ;write!
  (write! "models/stub/A.json" "{\"name\":\"A\"}")
  (write! "models/stub/B.json" "{\"name\":\"B\"}")
  (write! "models/other.json"
    "{\"api\":\"anthropic-messages\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"B\"]}"
  ) ;write!
  (write! "models/other/B.json" "{\"name\":\"B\"}")
  (write! "models/stub/planner.json" "{\"name\":\"planner\"}")
  (write! "models/stub/executor.json" "{\"name\":\"executor\"}")
) ;define

(define (chain id model)
  (string-append "{\"id\":\""
    id
    "\",\"nodes\":["
    (if model (string-append "{\"provider\":\"stub\",\"model\":\"" model "\"}") "")
    "]}"
  ) ;string-append
) ;define

(define (exercise fast?)
  (define file (path->string (path-join dir (uuid4))))
  (define app
    (make-pi-app
      :terminal (make-virtual-terminal :width 120 :height 32)
      :handler  (lambda args #t)
      :provider "stub"
      :model    "A"
      :models
      '(((provider . "stub") (id . "A") (name . "A"))
        ((provider . "other") (id . "B") (name . "B"))
        ((provider . "all-in-one") (id . "fast") (name . "Fast")))
    ) ;make-pi-app
  ) ;define
  (define events (pi-app-event-chan app))
  (define steering (make-chan 4))
  (define decisions '(#(0)))
  (define (choose factory-name args)
    (check factory-name => "questionnaire")
    (check (pair? args) => #t)
    (let ((choice (car decisions)))
      (set! decisions (cdr decisions))
      choice
    ) ;let
  ) ;define
  (define ui
    (append (list (cons 'preview (lambda args #t)) (cons 'custom choose))
      (make-extension-ui events #f)
    ) ;append
  ) ;define
  (define seen '())
  (define switched? #f)
  (define (footer-contains? text)
    (pi-app-poll-events! app)
    (string-contains? (cadr (component-render (pi-app-footer app) 120)) text)
  ) ;define
  (define (request provider cfg msgs sp tools emit timeout)
    (define id (pi-cfg-ref cfg 'model-id))
    (pi-app-poll-events! app)
    (set! seen (append seen (list (cons provider id))))
    (let ((footer (cadr (component-render (pi-app-footer app) 120))))
      (cond ((equal? id "planner")
             (check (string-contains? footer "all-in-one/best") => #t)
            ) ;
            ((equal? id "executor")
             (check (string-contains? footer "all-in-one/fast") => #t)
            ) ;
            ((equal? id "A")
             (check (string-contains? footer "(stub) A") => #t)
             (check (string-contains? footer "planner") => #f)
             (check (string-contains? footer "executor") => #f)
            ) ;
            (else (check (string-contains? footer "(other) B") => #t)
              (check (string-contains? footer "planner") => #f)
              (check (string-contains? footer "executor") => #f)
            ) ;else
      ) ;cond
    ) ;let
    (when (and (not switched?) (= (length seen) 4))
      (set! switched? #t)
      (pi-app-submit! app "/model other/B")
      (pi-app-poll-events! app)
      (check (footer-contains? "(other) B") => #t)
      (check (footer-contains? "all-in-one/fast") => #f)
      (chan-send! steering "continue" 1000)
    ) ;when
    (pi-assistant-message
      (list
        (pi-text-block (case (length seen)
                             ((1 2) "ordinary")
                             ((3) "Plan:\n1. Step one\n2. Step two\n3. Step three")
                             ((4) "[DONE:1]")
                             ((5) "[DONE:2]")
                             ((6) "[DONE:3]")
                             (else "ordinary")
                       ) ;case
        ) ;pi-text-block
      ) ;list
      :provider provider
      :model    id
    ) ;pi-assistant-message
  ) ;define
  (define base
    (list '(provider . "stub")
      '(model-id . "A")
      '(api-key . "test")
      '(tools "read")
      (cons 'config-dir (path dir))
      (cons 'models-store (pi-build-user-catalog dir))
      (cons 'extension-ui ui)
      (cons 'request-fn request)
    ) ;list
  ) ;define
  (define cfg base)
  (define box (pi-make-effective-cfg-box base))
  (define (restart!)
    (let ((reg (make-extension-registry)))
      (check (cdr (assq 'status (pi-load-extension "gfcode/plan-mode/index.scm" reg)))
        =>
        'ok
      ) ;check
      (set-default-extension-registry! reg)
      (set! cfg base)
      (set! box (pi-make-effective-cfg-box base))
    ) ;let
  ) ;define
  (define (job! job)
    (set! cfg
      (pi-worker-handle-job job
        '((no-skills . #t) (no-auto-compact . #t))
        cfg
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
  ) ;define
  (define (submit! command)
    (job! (list 'extension_command command ""))
  ) ;define
  (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
  (pi-chain-reset-state!)
  (write! "all-in-one.json"
    (string-append "{\"provider\":\"all-in-one\",\"continuous\":false,\"chains\":["
      (chain "best" "planner")
      ","
      (chain "fast" (and fast? "executor"))
      "]}"
    ) ;string-append
  ) ;write!
  (restart!)
  (job! (%pi-app-job-payload app "hello"))
  (job! (%pi-app-job-payload app "more context"))
  (check (footer-contains? "(stub) A") => #t)
  ;; 多轮普通对话后进入 /plan，再提交 task 走规划预览与决策（choose 0 执行）：
  ;; job! 后会话已进入执行阶段，seen 含 planner 与首轮执行请求
  (submit! "/plan")
  (job! (%pi-app-job-payload app "task"))
  (check (footer-contains? "all-in-one/best") => #f)
  (let ((execution (if fast? "executor" "A")))
    ;; list-tail seen 3 = (planner <execution> B B)：planner 请求生成计划，
    ;; 进入执行首用阶段默认（fast 有节点则 executor，否则回退规划前 A），
    ;; 执行中手动选 B 后下一次请求与自动续轮均为 B，阶段默认不再覆盖
    (check (list-tail seen 3)
      =>
      (list (cons "stub" execution) '("other" . "B") '("other" . "B"))
    ) ;check
    (check (pi-app-model app) => "B")
    (check (pi-cfg-ref (pi-effective-cfg-ref box) 'model-id) => "B")
    ;; 切模后页脚显示用户选择的模型，阶段默认（fast/best）不再覆盖
    (check (footer-contains? "(other) B") => #t)
    (check (footer-contains? "all-in-one/fast") => #f)
    (check (footer-contains? "all-in-one/best") => #f)
  ) ;let
  (set-default-extension-registry! #f)
) ;define

(dynamic-wind setup
  (lambda () (exercise #f) (exercise #t))
  (lambda () (rmtree dir #t))
) ;dynamic-wind

(check-report)
