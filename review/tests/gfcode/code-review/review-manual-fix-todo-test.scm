;; review-manual-fix-todo-test
;; 在真实 worker 任务与前台 TUI 状态下验收手动 /review 修复 Todo 全生命周期。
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
  (liii list)
  (liii string)
  (liii go)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii tui)
  (liii tui text-width)
  (liii pi ai message)
  (liii pi ai abort)
  (liii pi ai log)
  (liii pi ai config runtime)
  (liii pi code config)
  (liii pi code config user-catalog)
  (liii pi code core extensions)
  (liii pi code core session-manager)
  (gfcode view todo-item)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive state)
  (gfcode app interactive app-todos)
  (gfcode app interactive worker)
  (gfcode app interactive worker-model)
) ;import

(check-set-mode! 'report-failed)

(define review-json
  (string-append "{\"findings\":["
    "{\"severity\":\"CRITICAL\",\"file\":\"a.scm\",\"line\":1,\"category\":\"bug1\",\"message\":\"first problem full detail\"},"
    "{\"severity\":\"HIGH\",\"file\":\"b.scm\",\"line\":2,\"category\":\"bug2\",\"message\":\"second excluded detail\"},"
    "{\"severity\":\"HIGH\",\"file\":\"c.scm\",\"line\":3,\"category\":\"bug3\",\"message\":\"third problem full detail\"}]}"
  ) ;string-append
) ;define

(define (strip s)
  (strip-ansi s)
) ;define

(define* (make-harness (options-aware? #f))
  (let* ((dir (path->string (path-join (path-temp-dir) (uuid4))))
         (file
           (path->string (path-join dir (string-append (uuid4) ".jsonl")))
         ) ;file
         (vt (make-virtual-terminal :width 100 :height 28))
         (app
           (make-pi-app
             :terminal vt
             :handler  (lambda args #t)
             :provider "stub"
             :model    "A"
             :models
             '(((provider . "stub") (id . "A") (name . "A") (reasoning . #t)))
           ) ;make-pi-app
         ) ;app
         (events (pi-app-event-chan app))
         (notices '())
         (editor-input "1,3")
         (notify
           (lambda (text)
             (set! notices (append notices (list text)))
             (pi-tui-send-event! events (list 'tps_report text))
             #t
           ) ;lambda
         ) ;notify
         (ui
           (lambda (key title . rest)
             (case key
              ((preview) #t)
              ((select) "自定义修复")
              ((editor) editor-input)
              ((widget status)
               (let ((value (and (pair? rest) (car rest)))
                     (opts
                       (if (and (pair? rest) (pair? (cdr rest))) (list (cadr rest)) '())
                     ) ;opts
                    ) ;
                 (apply handle-extension-ui! app key title value opts)
                 #t
               ) ;let
              ) ;
              ((notify) (notify title))
              (else #f)
             ) ;case
           ) ;lambda
         ) ;ui
         (ui-alist
           (if options-aware?
             (list (cons 'notify notify)
               (cons 'preview (lambda (title lines opts) #t))
               (cons 'select (lambda (title choices opts) "自定义修复"))
               (cons 'editor (lambda (title text opts) editor-input))
               (cons 'widget (lambda (title value . opts) (apply ui 'widget title value opts)))
               (cons 'status (lambda (title value) (ui 'status title value)))
             ) ;list
             (list (cons 'notify notify)
               (cons 'preview (lambda (title lines) #t))
               (cons 'select (lambda (title choices) "自定义修复"))
               (cons 'editor (lambda (title text) editor-input))
               (cons 'widget (lambda (title value . opts) (apply ui 'widget title value opts)))
               (cons 'status (lambda (title value) (ui 'status title value)))
             ) ;list
           ) ;if
         ) ;ui-alist
         (base (list '(provider . "stub")
                 '(model-id . "A")
                 '(api-key . "stub-key")
                 (cons 'tools '())
                 (cons 'config-dir (path dir))
                 (cons 'models-store (pi-build-user-catalog dir))
                 (cons 'extension-ui ui-alist)
                 (cons 'extension-context #f)
               ) ;list
         ) ;base
         (box (pi-make-effective-cfg-box base))
         (reg (make-extension-registry))
         (h
           (list (cons 'app app)
             (cons 'vt vt)
             (cons 'file file)
             (cons 'dir dir)
             (cons 'ui ui)
             (cons 'notify notify)
             (cons 'notices (lambda () notices))
             (cons 'editor! (lambda (s) (set! editor-input s)))
             (cons 'base base)
             (cons 'eff-box box)
             (cons 'steering (make-chan 16))
           ) ;list
         ) ;h
        ) ;
    (path-mkdir dir :parents #t :exist-ok #t)
    (path-write-text (path-join dir "review-file.scm") "(define x 1)\n")
    (pi-load-extension
      (path->string
        (path-resolve
          (path (if (path-exists? (path "review/gfcode/code-review/index.scm"))
                  "review/gfcode/code-review/index.scm"
                  "gfcode/code-review/index.scm"
                ) ;if
          ) ;path
        ) ;path-resolve
      ) ;path->string
      reg
    ) ;pi-load-extension
    (set-default-extension-registry! reg)
    (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
    h
  ) ;let*
) ;define*

(define (%ref h k)
  (cdr (assq k h))
) ;define

(define (cleanup! h)
  (pi-abort-reset!)
  (pi-log-reset!)
  (set-default-extension-registry! #f)
  (rmtree (%ref h 'dir) #t)
) ;define

(define (run-job! h job request-fn)
  (let* ((app (%ref h 'app))
         (events (pi-app-event-chan app))
         (cfg (pi-cfg-merge (%ref h 'base) (list (cons 'request-fn request-fn))))
         (_ (pi-effective-cfg-set! (%ref h 'eff-box) cfg))
         (next (pi-worker-handle-job job
                 '((no-skills . #t) (no-auto-compact . #t))
                 cfg
                 (vector (%ref h 'file))
                 events
                 (pi-app-abort-chan app)
                 (cdr (assq 'steering h))
                 #f
                 (%ref h 'eff-box)
                 (pi-app-request-selection-chan app)
               ) ;pi-worker-handle-job
         ) ;next
        ) ;
    (pi-effective-cfg-set! (%ref h 'eff-box) next)
    (pi-app-poll-events! app)
  ) ;let*
) ;define

(define (fix-widget-lines app)
  (extension-ui-state-ref (%pi-app-extension-ui app) 'widget "review-fix")
) ;define

(define (fix-status app)
  (extension-ui-state-ref (%pi-app-extension-ui app) 'status "review-fix")
) ;define

(define (review-job)
  (list 'extension_command "/review" "review-file.scm")
) ;define

;; 场景 1：自定义 1,3 → Todo 保留 #1 #3、/todos 完整描述且 Esc 不中断 → agent_end 后清理并摘要
(let ((h (make-harness)))
  (dynamic-wind (lambda () (pi-log-init! (%ref h 'dir)))
    (lambda ()
     ((%ref h 'editor!) "1,3")
     (let ((calls 0) (after-todos #f))
       (run-job! h
         (review-job)
         (lambda (p eff msgs sp tools emit timeout)
           (set! calls (+ calls 1))
           (let ((app (%ref h 'app)))
             (cond
              ((= calls 1)
               (check (fix-widget-lines app) => #f)
               (pi-assistant-message (list (pi-text-block review-json)) :stop-reason "stop")
              ) ;
              ((= calls 2)
               (let ((text (string-join (map strip (fix-widget-lines app)) "\n")))
                 (check-true (string-contains? text "#1"))
                 (check-true (string-contains? text "#3"))
                 (check-false (string-contains? text "#2"))
               ) ;let
               (check (fix-status app) => "🔧 Fix 0/2")
               (check (pi-app-try-todos! app "/todos" "") => #t)
               (check (pi-app-todos-active? app) => #t)
               (let-values (((raw-frame _) (pi-app-frame-lines app)))
                 (let ((frame (map strip raw-frame)))
                   (check-true (any (lambda (l) (string-contains? l "first problem full detail")) frame)
                   ) ;check-true
                 ) ;let
               ) ;let-values
               (pi-app-handle-input! app 'escape)
               (check (pi-app-todos-active? app) => #f)
               (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
               (set! after-todos #t)
               (chan-send! (%ref h 'steering) "continue fixing" 0)
               (pi-assistant-message (list (pi-text-block "[FIX:1:START]"))
                 :stop-reason "stop"
               ) ;pi-assistant-message
              ) ;
              ((= calls 3)
               (check after-todos => #t)
               (let ((snap (pi-app-todos-snapshot app)))
                 (check (map todo-item-status snap) => '(in-progress pending))
               ) ;let
               (pi-assistant-message (list (pi-text-block "[FIX:1:FIXED] [FIX:3:SKIPPED] 已完成"))
                 :stop-reason "stop"
               ) ;pi-assistant-message
              ) ;
              (else (pi-assistant-message (list (pi-text-block "unexpected")) :stop-reason "stop")
              ) ;else
             ) ;cond
           ) ;let
         ) ;lambda
       ) ;run-job!
     ) ;let
     (let ((app (%ref h 'app)))
       (check (fix-widget-lines app) => #f)
       (check (fix-status app) => #f)
       (check (pi-app-todos-snapshot app) => '())
       (check (length ((%ref h 'notices))) => 1)
       (check-true
         (string-contains? (car ((%ref h 'notices))) "1/2 fixed, 1 skipped")
       ) ;check-true
     ) ;let
    ) ;lambda
    (lambda () (cleanup! h))
  ) ;dynamic-wind
) ;let

;; 场景 2：用户中止 → 未确认结算并清理（使用支持第 3 个 options 参数的回调）
(let ((h (make-harness #t)))
  (dynamic-wind (lambda () #t)
    (lambda ()
     ((%ref h 'editor!) "1,3")
     (let ((calls 0) (app (%ref h 'app)))
       (run-job! h
         (review-job)
         (lambda (p eff msgs sp tools emit timeout)
           (set! calls (+ calls 1))
           (cond
            ((= calls 1)
             (pi-assistant-message (list (pi-text-block review-json)) :stop-reason "stop")
            ) ;
            (else (check (fix-status app) => "🔧 Fix 0/2")
              (chan-send! (pi-app-abort-chan app) 'abort 0)
              (pi-assistant-message (list (pi-text-block "partial")) :stop-reason "aborted")
            ) ;else
           ) ;cond
         ) ;lambda
       ) ;run-job!
       (pi-abort-reset!)
       (pi-app-poll-events! app)
       (check (fix-widget-lines app) => #f)
       (check (fix-status app) => #f)
       (check (pi-app-todos-snapshot app) => '())
       (check-true (any (lambda (s) (string-contains? s "0/2 fixed")) ((%ref h 'notices)))
       ) ;check-true
     ) ;let
    ) ;lambda
    (lambda () (cleanup! h))
  ) ;dynamic-wind
) ;let

;; 场景 3：Provider 在修复 follow-up 中直接抛异常 → 异常出口清理 Todo，错误与 agent_settled 保留
(let ((h (make-harness)))
  (dynamic-wind (lambda () #t)
    (lambda ()
     ((%ref h 'editor!) "1,3")
     (let ((calls 0) (app (%ref h 'app)))
       (run-job! h
         (review-job)
         (lambda (p eff msgs sp tools emit timeout)
           (set! calls (+ calls 1))
           (if (= calls 1)
             (pi-assistant-message (list (pi-text-block review-json)) :stop-reason "stop")
             (begin
               (check (fix-status app) => "🔧 Fix 0/2")
               (error 'provider-crash "provider exploded during fix")
             ) ;begin
           ) ;if
         ) ;lambda
       ) ;run-job!
       (check (fix-widget-lines app) => #f)
       (check (fix-status app) => #f)
       (check (pi-app-todos-snapshot app) => '())
       (check (length ((%ref h 'notices))) => 0)
     ) ;let
    ) ;lambda
    (lambda () (cleanup! h))
  ) ;dynamic-wind
) ;let

;; 场景 4：连续 Review 不继承上一轮进度或编号
(let ((h (make-harness)))
  (dynamic-wind (lambda () #t)
    (lambda ()
      (let ((calls 0) (app (%ref h 'app)))
        ((%ref h 'editor!) "1")
        (run-job! h
          (review-job)
          (lambda (p eff msgs sp tools emit timeout)
            (set! calls (+ calls 1))
            (cond
             ((= calls 1)
              (pi-assistant-message (list (pi-text-block review-json)) :stop-reason "stop")
             ) ;
             ((= calls 2)
              (pi-assistant-message (list (pi-text-block "[FIX:1:FIXED]"))
                :stop-reason "stop"
              ) ;pi-assistant-message
             ) ;
             (else (pi-assistant-message (list (pi-text-block "done")) :stop-reason "stop"))
            ) ;cond
          ) ;lambda
        ) ;run-job!
        (check (fix-status app) => #f)
        ((%ref h 'editor!) "3")
        (set! calls 0)
        (run-job! h
          (review-job)
          (lambda (p eff msgs sp tools emit timeout)
            (set! calls (+ calls 1))
            (cond
             ((= calls 1)
              (pi-assistant-message (list (pi-text-block review-json)) :stop-reason "stop")
             ) ;
             ((= calls 2)
              (check (fix-status app) => "🔧 Fix 0/1")
              (let ((snap (pi-app-todos-snapshot app)))
                (check (map todo-item-id snap) => '(3))
                (check (map todo-item-status snap) => '(pending))
              ) ;let
              (pi-assistant-message (list (pi-text-block "[FIX:3:FIXED]"))
                :stop-reason "stop"
              ) ;pi-assistant-message
             ) ;
             (else (pi-assistant-message (list (pi-text-block "done")) :stop-reason "stop"))
            ) ;cond
          ) ;lambda
        ) ;run-job!
        (check (fix-status app) => #f)
        (check (length ((%ref h 'notices))) => 2)
      ) ;let
    ) ;lambda
    (lambda () (cleanup! h))
  ) ;dynamic-wind
) ;let

(check-report)
