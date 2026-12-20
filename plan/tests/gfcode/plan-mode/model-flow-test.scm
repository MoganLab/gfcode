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
;; 检查实际请求、页脚、手动切模和会话投影，不访问网络。
(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii list)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii string)
  (liii tui)
  (liii tui component)
  (liii pi ai message)
  (liii pi ai config runtime)
  (liii pi code modes flow)
  (liii pi code core extensions)
  (liii pi code session-state)
  (liii pi code all-in-one state)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

(define dir (path->string (path-join (path-temp-dir) (uuid4))))

(define (write! name text)
  (path-write-text (path->string (path-join dir name)) text)
) ;define

(define (setup)
  (path-mkdir (path-join dir "models" "stub") :parents #t)
  (write! "models/providers.json" "[\"stub\"]")
  (write! "auth.json" "{\"stub\":{\"type\":\"api_key\",\"key\":\"test\"}}")
  (write! "models/stub.json"
    "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"planner\",\"executor\"]}"
  ) ;write!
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
        '(model-id . "A")
        '(tools "read")
        (cons 'config-dir (path dir))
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
  (run #f)
  (check (footer-contains? "all-in-one/") => #f)
  (when (and best? fast?)
    (check (pi-session-state-of file) => #f)
  ) ;when
  (run #f)
  (let ((planning (if best? "planner" "B")) (execution (if fast? "executor" "B")))
    (check seen
      =>
      (list (if best? "planner" "A") planning planning execution execution "B")
    ) ;check
  ) ;let
) ;define
(dynamic-wind setup
  (lambda () (exercise #t #t) (exercise #t #f) (exercise #f #t) (exercise #f #f))
  (lambda () (rmtree dir #t))
) ;dynamic-wind

(check-report)
