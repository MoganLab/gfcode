;; review-auto-fix-todo
;; 在真实自动流程与扩展事件链下验收 /review --auto 的逐轮 Fix Todo。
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
  (only (liii os) getcwd chdir)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii go)
  (liii tui)
  (liii pi ai message)
  (liii pi ai abort)
  (liii pi code config user-catalog)
  (only (liii pi ai config runtime) pi-cfg-set pi-cfg-merge)
  (liii pi code core extensions)
  (liii pi code core extensions runtime)
  (liii pi code core session-manager)
  (liii pi code core tools bash)
  (gfcode view todo-item)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive app-todos)
  (gfcode app interactive worker-extension-command)
) ;import

(check-set-mode! 'report-failed)

(define (run-git! dir args)
  (pi-execute-bash (list (cons "command" (string-append "cd \"" dir "\" && git " args)))
    :timeout 30
  ) ;pi-execute-bash
) ;define

(define (setup-repo!)
  (let ((dir (path->string (path-join (path-temp-dir) (uuid4)))))
    (path-mkdir (path-join dir "models" "stub") :parents #t :exist-ok #t)
    (path-write-text (path-join dir "models/providers.json") "[\"stub\"]")
    (path-write-text (path-join dir "auth.json")
      "{\"stub\":{\"type\":\"api_key\",\"key\":\"stub-key\"}}"
    ) ;path-write-text
    (path-write-text (path-join dir "models/stub.json")
      "{\"api\":\"openai-completions\",\"baseUrl\":\"http://127.0.0.1:1\",\"models\":[\"planner\",\"A\"]}"
    ) ;path-write-text
    (path-write-text (path-join dir "models/stub/A.json") "{\"name\":\"A\"}")
    (path-write-text (path-join dir "models/stub/planner.json")
      "{\"name\":\"planner\"}"
    ) ;path-write-text
    (path-write-text (path-join dir "all-in-one.json")
      "{\"provider\":\"all-in-one\",\"continuous\":false,\"chains\":[{\"id\":\"best\",\"nodes\":[{\"provider\":\"stub\",\"model\":\"planner\"}]}]}"
    ) ;path-write-text
    (path-write-text (path-join dir "a.scm") "(define a 1)\n")
    (path-write-text (path-join dir "b.scm") "(define b 1)\n")
    (run-git! dir
      "init -b main && git config user.email a@b && git config user.name test"
    ) ;run-git!
    (run-git! dir "add a.scm b.scm && git commit -m base")
    (path-write-text (path-join dir "a.scm") "(define a 2)\n")
    (path-write-text (path-join dir "b.scm") "(define b 2)\n")
    dir
  ) ;let
) ;define

(define (review-json items)
  (string-append "{\"findings\":[" (string-join items ",") "]}")
) ;define

(define (finding-json sev file line cat)
  (string-append "{\"severity\":\""
    sev
    "\",\"file\":\""
    file
    "\",\"line\":"
    (number->string line)
    ",\"category\":\""
    cat
    "\",\"message\":\""
    cat
    " full description\"}"
  ) ;string-append
) ;define

(define (fix-lines app)
  (extension-ui-state-ref (%pi-app-extension-ui app) 'widget "review-fix")
) ;define

(define (fix-status app)
  (extension-ui-state-ref (%pi-app-extension-ui app) 'status "review-fix")
) ;define

(define (fix-snapshot app)
  (pi-app-todos-snapshot app)
) ;define

(define (make-ui app notices)
  (lambda (key title . rest)
    (let ((value (and (pair? rest) (car rest)))
          (opts
            (if (and (pair? rest) (pair? (cdr rest))) (list (cadr rest)) '())
          ) ;opts
         ) ;
      (cond ((memq key '(widget status))
             (apply handle-extension-ui! app key title value opts)
             #t
            ) ;
            ((eq? key 'notify) (set-car! notices (append (car notices) (list title))) #t)
            (else #f)
      ) ;cond
    ) ;let
  ) ;lambda
) ;define

(define (assistant text)
  (pi-assistant-message text :stop-reason "stop" :provider "stub" :model "A")
) ;define

(define (user-prompt-text msgs)
  (let ((u (filter pi-user-message? msgs)))
    (and (pair? u) (pi-user-message-content (car (reverse u))))
  ) ;let
) ;define

(define (min a b)
  (if (< a b) a b)
) ;define

(define (make-ui-alist ui)
  (list (cons 'widget (lambda (title value . opts) (apply ui 'widget title value opts)))
    (cons 'status (lambda (title value) (ui 'status title value)))
    (cons 'notify (lambda (text) (ui 'notify text)))
  ) ;list
) ;define

(define (review-reply counter answers app checks)
  (let ((idx (vector-ref counter 0)))
    (vector-set! counter 0 (+ idx 1))
    (check (fix-lines app) => #f)
    (check (fix-status app) => #f)
    (set-car! checks
      (append (car checks) (list (list 'review idx (fix-snapshot app))))
    ) ;set-car!
    (pi-assistant-message
      (list
        (pi-text-block
          (list-ref answers (min idx (- (length answers) 1)))
        ) ;pi-text-block
      ) ;list
      :stop-reason "stop"
      :provider    "stub"
      :model       "planner"
    ) ;pi-assistant-message
  ) ;let
) ;define

(define (count-tail-assistant msgs)
  (let loop
    ((xs (reverse msgs)) (n 0))
    (cond ((null? xs) n)
          ((pi-user-message? (car xs)) n)
          ((pi-assistant-message? (car xs)) (loop (cdr xs) (+ n 1)))
          (else (loop (cdr xs) n))
    ) ;cond
  ) ;let
) ;define

(define (fix-reply counter fix-fn eff msgs sp app checks)
  (let ((step (count-tail-assistant msgs)))
    (when (= step 0)
      (vector-set! counter 0 (+ (vector-ref counter 0) 1))
    ) ;when
    (fix-fn (vector-ref counter 0) step (user-prompt-text msgs) eff msgs app checks)
  ) ;let
) ;define

(define current-abort-chan #f)

(define (run-auto! review-answers fix-fn)
  (let* ((dir (setup-repo!))
         (file (path->string (path-join dir "session.jsonl")))
         (app
           (make-pi-app
             :terminal (make-virtual-terminal :width 120 :height 32)
             :handler  (lambda args #t)
             :provider "stub"
             :model    "A"
             :models
             (list '((provider . "stub") (id . "A") (name . "A"))
               '((provider . "all-in-one") (id . "best") (name . "best"))
             ) ;list
           ) ;make-pi-app
         ) ;app
         (ev-chan (make-chan 512))
         (abort-chan (make-chan 8))
         (notices (list '()))
         (ui (make-ui app notices))
         (ui-alist (make-ui-alist ui))
         (review-calls (vector 0))
         (fix-calls (vector 0))
         (checks (list '()))
         (reg (make-extension-registry))
         (orig-cwd (getcwd))
         (base (list '(provider . "stub")
                 '(model-id . "A")
                 '(api-key . "stub-key")
                 (cons 'tools '(read))
                 (cons 'config-dir dir)
                 (cons 'models-store (pi-build-user-catalog dir))
                 (cons 'extension-ui ui-alist)
                 (cons 'registry reg)
               ) ;list
         ) ;base
        ) ;
    (pi-load-extension (path->string (path-resolve (path "gfcode/code-review/index.scm")))
      reg
    ) ;pi-load-extension
    (set-default-extension-registry! reg)
    (save-session-header! file "worker" "2026-01-01T00:00:00Z" dir)
    (set! current-abort-chan abort-chan)
    (pi-abort-arm-chan! abort-chan #f)
    (dynamic-wind (lambda () (chdir dir))
      (lambda ()
        (let* ((req
                 (lambda (provider eff msgs sp tools emit timeout)
                   (let ((sys-text (if (string? sp) sp (object->string sp))))
                     (if (string-contains? sys-text "You are a code reviewer")
                       (review-reply review-calls review-answers app checks)
                       (fix-reply fix-calls fix-fn eff msgs sp app checks)
                     ) ;if
                   ) ;let
                 ) ;lambda
               ) ;req
               (cfg (bind-extension-runtime (pi-cfg-set base 'request-fn req) file))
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
    (list (fix-lines app)
      (fix-status app)
      (vector-ref review-calls 0)
      (vector-ref fix-calls 0)
      (car checks)
      (car notices)
    ) ;list
  ) ;let*
) ;define

(define high-one
  (review-json (list (finding-json "HIGH" "a.scm" 1 "bug-a")
                 (finding-json "HIGH" "b.scm" 2 "bug-b")
               ) ;list
  ) ;review-json
) ;define

(define high-two
  (review-json (list (finding-json "MEDIUM" "c.scm" 3 "perf-c")
                 (finding-json "HIGH" "d.scm" 4 "bug-d")
               ) ;list
  ) ;review-json
) ;define

;; 1. 原始 selection、正文进度、跨轮次隔离与第 6 次复审不创建 Todo
(let ((res
        (run-auto! (list high-one high-two high-one high-one high-one high-one)
          (lambda (round step prompt eff msgs app checks)
            (when (= step 0)
              (set-car! checks
                (append (car checks)
                  (list (list 'fix-start
                          round
                          (map todo-item-id (fix-snapshot app))
                          (map todo-item-status (fix-snapshot app))
                        ) ;list
                  ) ;list
                ) ;append
              ) ;set-car!
              (check (string-contains? prompt "[FIX:") => #t)
              (check (string-contains? prompt "禁止改写提交历史") => #t)
              (let ((expected-ids (if (= round 2) '(1) '(1 2))))
                (check (map todo-item-id (fix-snapshot app)) => expected-ids)
              ) ;let
            ) ;when
            (if (= step 0)
              (begin
                ;; 第一轮助手消息包含思考标记和正文标记 + 工具调用，触发 turn_end
                (pi-assistant-message
                  (list (pi-thinking-block "[FIX:2:FIXED]")
                    (pi-text-block "[FIX:1:START]")
                    (pi-tool-call-block (string-append "tc-" (number->string round))
                      "read"
                      '(("path" . "a.scm"))
                    ) ;pi-tool-call-block
                  ) ;list
                  :stop-reason "toolUse"
                  :provider    "stub"
                  :model       "A"
                ) ;pi-assistant-message
              ) ;begin
              (begin
                (if (= round 2)
                  (check (fix-status app) => "🔧 Fix 0/1")
                  (begin
                    (check (fix-status app) => "🔧 Fix 0/2")
                    (check (map todo-item-status (fix-snapshot app)) => '(in-progress pending))
                  ) ;begin
                ) ;if
                (assistant (if (= round 2) "[FIX:1:FIXED]" "[FIX:2:FIXED] [FIX:1:SKIPPED]"))
              ) ;begin
            ) ;if
          ) ;lambda
        ) ;run-auto!
      ) ;res
     ) ;
  (check (list-ref res 2) => 6)
  (check (list-ref res 3) => 5)
  (check (list-ref res 0) => #f)
  (check (list-ref res 1) => #f)
  (let* ((log (list-ref res 4))
         (starts
           (filter (lambda (e) (eq? (car e) 'fix-start)) log)
         ) ;starts
        ) ;
    (check (map cadr starts) => '(1 2 3 4 5))
    (check (map caddr starts) => '((1 2) (1) (1 2) (1 2) (1 2)))
    (check (map cadddr starts)
      =>
      '((pending pending)
        (pending)
        (pending pending)
        (pending pending)
        (pending pending))
    ) ;check
  ) ;let*
  (check-true (any (lambda (n) (string-contains? n "1/2 fixed, 1 skipped")) (list-ref res 5))
  ) ;check-true
  (check-true (any (lambda (n) (string-contains? n "1/1 fixed")) (list-ref res 5))
  ) ;check-true
) ;let

;; 2. 第一轮修复返回失败（stop-reason=error）：清理 Todo 并停止后续复审
(let ((res
        (run-auto! (list high-one)
          (lambda (round step prompt eff msgs app checks)
            (check (fix-status app) => "🔧 Fix 0/2")
            (pi-assistant-message (list (pi-text-block "provider error"))
              :stop-reason "error"
            ) ;pi-assistant-message
          ) ;lambda
        ) ;run-auto!
      ) ;res
     ) ;
  (check (list-ref res 2) => 1)
  (check (list-ref res 3) => 1)
  (check (list-ref res 0) => #f)
  (check (list-ref res 1) => #f)
  (check-true (any (lambda (n) (string-contains? n "0/2 fixed")) (list-ref res 5))
  ) ;check-true
) ;let

;; 3. Provider 抛异常：清理 Todo，不进入下一轮复审
(let ((res
        (run-auto! (list high-one)
          (lambda (round step prompt eff msgs app checks)
            (check (fix-status app) => "🔧 Fix 0/2")
            (error 'provider-crash "boom")
          ) ;lambda
        ) ;run-auto!
      ) ;res
     ) ;
  (check (list-ref res 2) => 1)
  (check (list-ref res 3) => 1)
  (check (list-ref res 0) => #f)
  (check (list-ref res 1) => #f)
  (check-false (pair? (list-ref res 5)))
) ;let

;; 4. 用户中止：当前 Fix 结算未确认项并清理，不进入下一轮复审
(let ((res (run-auto! (list high-one)
             (lambda (round step prompt eff msgs app checks)
               (chan-send! current-abort-chan 'abort 0)
               (assistant "partial")
             ) ;lambda
           ) ;run-auto!
      ) ;res
     ) ;
  (check (list-ref res 2) => 1)
  (check (list-ref res 3) => 1)
  (check (list-ref res 0) => #f)
  (check (list-ref res 1) => #f)
  (check-true (any (lambda (n) (string-contains? n "0/2 fixed")) (list-ref res 5))
  ) ;check-true
) ;let

(check-report)
