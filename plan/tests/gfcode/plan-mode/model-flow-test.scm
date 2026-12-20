;; model-flow
;; 使用临时模型目录和真实 Plan 会话流程，检查细化、执行续轮与回退。
;;
;; 语法
;; ----
;; (exercise best? fast?)
;;
;; 参数
;; ----
;; best?、fast? 决定对应链是否包含节点。
;;
;; 返回值
;; ----
;; 进入规划时普通模型为 A，随后改选 B；无 fast 时执行首轮与续轮必须用 A，完成后用 B。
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

(define (exercise best? fast?)
  (define file (path->string (path-join dir (uuid4))))
  (define app
    (make-pi-app
      :terminal (make-virtual-terminal :width 120 :height 32)
      :provider "stub"
      :model    "A"
    ) ;make-pi-app
  ) ;define
  (define selected "A")
  (define seen '())
  (define decisions '(#(2) #("refine") #(0)))
  (define (choose qs)
    (let ((choice (car decisions)))
      (set! decisions (cdr decisions))
      choice
    ) ;let
  ) ;define
  (define (footer-contains? text)
    (pi-app-poll-events! app)
    (string-contains? (list-ref (component-render (pi-app-footer app) 120) 1) text)
  ) ;define
  (define (request p cfg msgs sp tools emit timeout)
    (define id (pi-cfg-ref cfg 'model-id))
    (set! seen (append seen (list id)))
    (when (equal? id "planner")
      (check (footer-contains? "all-in-one/best") => #t)
    ) ;when
    (when (equal? id "executor")
      (check (footer-contains? "all-in-one/fast") => #t)
    ) ;when
    (when (and (not fast?) (memv (length seen) '(4 5)))
      (check (footer-contains? "(stub) A") => #t)
    ) ;when
    (pi-assistant-message
      (list
        (pi-text-block (case (length seen)
                             ((1 2 3) "Plan:\n1. Inspect files\n2. Run tests")
                             ((4) "[DONE:1]")
                             ((5) "[DONE:2]")
                             (else "ordinary")
                       ) ;case
        ) ;pi-text-block
      ) ;list
      :provider p
      :model    id
    ) ;pi-assistant-message
  ) ;define
  (define (run flag)
    (define reg (make-extension-registry))
    (define ui
      (append (list (cons 'preview (lambda args #t)) (cons 'questionnaire choose))
        (make-extension-ui (pi-app-event-chan app) #f)
      ) ;append
    ) ;define
    (check (cdr (assq 'status (pi-load-extension "gfcode/plan-mode/index.scm" reg)))
      =>
      'ok
    ) ;check
    (for-each
      (lambda (aug) (aug '() (list (cons 'plan flag))))
      (extension-registry-augmenters-list reg)
    ) ;for-each
    (run-session-flow '((no-skills . #t) (no-auto-compact . #t))
      (list '(provider . "stub")
        (cons 'model-id selected)
        '(tools "read")
        (cons 'config-dir (path dir))
        (cons 'models-store (pi-build-user-catalog dir))
        (cons 'registry reg)
        (cons 'extension-ui ui)
        (cons 'prepare-request (lambda (base) (pi-cfg-set base 'model-id selected)))
        (cons 'request-fn request)
      ) ;list
      "task"
      #f
      (lambda args #t)
      file
    ) ;run-session-flow
  ) ;define
  (pi-chain-reset-state!)
  (write! "all-in-one.json"
    (string-append "{\"provider\":\"all-in-one\",\"continuous\":false,\"chains\":["
      (chain "best" (and best? "planner"))
      ","
      (chain "fast" (and fast? "executor"))
      "]}"
    ) ;string-append
  ) ;write!
  (run #t)
  (when best?
    (check (pi-session-state-of file) => #f)
  ) ;when
  (set! selected "B")
  (pi-app-apply-model-ui! app '((provider . "stub") (id . "B")))
  (run #f)
  (check (footer-contains? "(stub) B") => #t)
  (when best?
    (check (pi-session-state-of file) => #f)
  ) ;when
  (run #f)
  (let ((planning (if best? "planner" "B")) (execution (if fast? "executor" "A")))
    (check seen
      =>
      (list (if best? "planner" "A") planning planning execution execution "B")
    ) ;check
  ) ;let
) ;define

(define (exercise-worker)
  (define file (path->string (path-join dir (uuid4))))
  (define app
    (make-pi-app
      :terminal (make-virtual-terminal :width 120 :height 32)
      :handler  (lambda args #t)
      :provider "stub"
      :model    "A"
      :models
      '(((provider . "stub") (id . "A")) ((provider . "other") (id . "B")))
    ) ;make-pi-app
  ) ;define
  (define events (pi-app-event-chan app))
  (define ui
    (append (list (cons 'preview (lambda args #t)) (cons 'questionnaire (lambda args #(0))))
      (make-extension-ui events #f)
    ) ;append
  ) ;define
  (define seen '())
  (define (request provider cfg msgs sp tools emit timeout)
    (define id (pi-cfg-ref cfg 'model-id))
    (pi-app-poll-events! app)
    (set! seen (append seen (list (cons provider id))))
    (let ((footer (cadr (component-render (pi-app-footer app) 120))))
      (cond ((equal? id "planner")
             (check (string-contains? footer "all-in-one/best") => #t)
            ) ;
            ((equal? id "A")
             (check (string-contains? footer "(stub) A") => #t)
             (check (string-contains? footer "planner") => #f)
             (check (pi-cfg-ref cfg 'api-key) => "test")
             (check (pi-cfg-ref cfg 'provider-api) => "openai-completions")
            ) ;
            (else (check (string-contains? footer "(other) B") => #t))
      ) ;cond
    ) ;let
    (pi-assistant-message
      (list
        (pi-text-block (case (length seen)
                             ((1) "Need more context")
                             ((2) "Plan:\n1. Inspect files\n2. Run tests")
                             ((3) "[DONE:1]\n[WAIT] Please confirm")
                             ((4) "[DONE:2]")
                             (else "ordinary")
                       ) ;case
        ) ;pi-text-block
      ) ;list
      :provider provider
      :model    id
    ) ;pi-assistant-message
  ) ;define
  (define base
    (list '(provider . "other")
      '(model-id . "B")
      '(api-key . "other-test")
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
        #f
        #f
        box
        (pi-app-request-selection-chan app)
      ) ;pi-worker-handle-job
    ) ;set!
    (pi-app-poll-events! app)
  ) ;define
  (define (submit! command)
    (pi-app-submit! app command)
    (job! (chan-try-recv! (pi-app-jobs-chan app) #f))
  ) ;define
  (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
  (write! "all-in-one.json"
    (string-append "{\"provider\":\"all-in-one\",\"continuous\":false,\"chains\":["
      (chain "best" "planner")
      "]}"
    ) ;string-append
  ) ;write!
  (restart!)
  (submit! "/plan task")
  (submit! "/model other/B")
  (job! (%pi-app-job-payload app "more context"))
  (check seen => '(("stub" . "planner") ("stub" . "planner") ("stub" . "A")))
  (check (pi-app-model app) => "B")
  (check (pi-cfg-ref (pi-effective-cfg-ref box) 'model-id) => "B")
  (restart!)
  (job! (%pi-app-job-payload app "confirmed"))
  (check
    (string-contains? (cadr (component-render (pi-app-footer app) 120)) "(other) B")
    =>
    #t
  ) ;check
  (let ((projection (pi-session-state-of file)))
    (check (and projection (cdr (assq 'model projection)))
      =>
      '((provider . "other") (modelId . "B"))
    ) ;check
  ) ;let
  (check
    (count (lambda (e) (equal? (json-ref e "type") "model_change"))
      (pi-read-session-entries file)
    ) ;count
    =>
    1
  ) ;check
  (job! (%pi-app-job-payload app "ordinary"))
  (check (list-tail seen 3) => '(("stub" . "A") ("other" . "B")))
  (set-default-extension-registry! #f)
) ;define

(dynamic-wind setup
  (lambda ()
    (exercise #t #t)
    (exercise #t #f)
    (exercise #f #t)
    (exercise #f #f)
    (exercise-worker)
  ) ;lambda
  (lambda () (rmtree dir #t))
) ;dynamic-wind

(check-report)
