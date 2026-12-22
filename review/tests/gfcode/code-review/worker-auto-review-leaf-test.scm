;; pi-tui-run-extension-command! auto-review 报告经运行时活跃叶写入
;; 验证 /review --auto 的审查报告通过扩展运行时的写入闸门持久化，
;; 成为活跃会话叶的子节点，而非绕过 leaf 直接追加为全局末条的同级。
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
;; 预先在会话文件中放入一条分支助手消息与一条后续用户消息，
;; 并把运行时 active-leaf 设到分支消息：旧实现用 persist-new-messages!
;; 会把报告 parentId 取为文件最后一条消息（用户消息），使报告脱离活跃
;; 分支；改为经 extension-write 写入后报告 parentId 应等于 active-leaf。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../guard" "../question")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii path)
  (liii json)
  (liii uuid)
  (liii shutil)
  (only (liii os) getcwd chdir)
  (liii pi ai message)
  (liii pi ai abort)
  (liii pi ai config runtime)
  (liii pi code config)
  (liii pi code core session-manager)
  (liii pi code core extensions)
  (liii pi code core extensions runtime)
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

(define (assistant-line id parent-id text)
  (string-append "{\"type\":\"message\",\"id\":\""
    id
    "\",\"parentId\":"
    (if parent-id (string-append "\"" parent-id "\"") "null")
    ",\"timestamp\":\"2026-01-01T00:00:00Z\","
    "\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":"
    (json->string text)
    "}]}}"
  ) ;string-append
) ;define

(define (user-line id parent-id text)
  (string-append "{\"type\":\"message\",\"id\":\""
    id
    "\",\"parentId\":"
    (if parent-id (string-append "\"" parent-id "\"") "null")
    ",\"timestamp\":\"2026-01-01T00:00:00Z\","
    "\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"text\",\"text\":"
    (json->string text)
    "}]}}"
  ) ;string-append
) ;define

(define (entry-parent-id line)
  (let ((obj (catch #t (lambda () (string->json (string-trim line))) (lambda _ #f))))
    (and obj (let ((p (assoc "parentId" obj))) (and p (cdr p))))
  ) ;let
) ;define

(define (entry-id line)
  (let ((obj (catch #t (lambda () (string->json (string-trim line))) (lambda _ #f))))
    (and obj (let ((p (assoc "id" obj))) (and p (cdr p))))
  ) ;let
) ;define

(define (entry-role line)
  (let* ((obj
           (catch #t (lambda () (string->json (string-trim line))) (lambda _ #f))
         ) ;obj
         (msg (and obj (assoc "message" obj)))
         (role-entry (and msg (assoc "role" (cdr msg))))
        ) ;
    (and role-entry (cdr role-entry))
  ) ;let*
) ;define

(let ((dir (setup-repo!)))
  (let* ((file (path->string (path-join dir "session.jsonl")))
         (reg (make-extension-registry))
         (ev-chan (make-chan 64))
         (review-answers '("MEDIUM"))
         (orig-cwd (getcwd))
        ) ;
    (pi-load-extension (path->string (path-resolve (path "gfcode/code-review/index.scm")))
      reg
    ) ;pi-load-extension
    (set-default-extension-registry! reg)
    ;; 预置会话：header、分支助手 b1（parent root）、用户 u1（parent root，文件末条）
    (path-write-text file
      (string-append "{\"type\":\"session\",\"id\":\"root\",\"timestamp\":\"2026-01-01T00:00:00Z\",\"cwd\":\""
        dir
        "\",\"version\":3}\n"
        (assistant-line "b1" "root" "branch answer")
        "\n"
        (user-line "u1" "root" "user question")
        "\n"
      ) ;string-append
    ) ;path-write-text
    (dynamic-wind (lambda () (chdir dir))
      (lambda ()
        (let* ((base (list '(provider . "stub")
                       '(model-id . "A")
                       '(api-key . "stub-key")
                       (cons 'tools '())
                       (cons 'config-dir dir)
                       '(active-leaf . "b1")
                     ) ;list
               ) ;base
               (bound (bind-extension-runtime base file))
               (request-fn
                 (lambda (provider eff msgs sp tools emit timeout)
                   (let ((m (pi-cfg-ref eff 'model-id)))
                     (pi-assistant-message (list (pi-text-block (json-answer "MEDIUM")))
                       :stop-reason "stop"
                       :provider    "stub"
                       :model       m
                     ) ;pi-assistant-message
                   ) ;let
                 ) ;lambda
               ) ;request-fn
               (cfg (pi-cfg-set bound 'request-fn request-fn))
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
      ) ;lambda
    ) ;dynamic-wind
    (let drain
      ((ev (chan-try-recv! ev-chan #f)))
      (when ev
        (drain (chan-try-recv! ev-chan #f))
      ) ;when
    ) ;let
    (let* ((lines (path-read-lines file))
           (report-entry
             (let find
               ((rest lines))
               (cond ((null? rest) #f)
                     ((and (equal? (entry-role (car rest)) "assistant")
                        (not (equal? (entry-id (car rest)) "b1"))
                      ) ;and
                      (car rest)
                     ) ;
                     (else (find (cdr rest)))
               ) ;cond
             ) ;let
           ) ;report-entry
          ) ;
      (check-true (string? report-entry))
      (when report-entry
        ;; 报告应挂在运行时活跃叶 b1 下，而非全局文件末条 u1 下
        (check (entry-parent-id report-entry) => "b1")
        (check-true (not (equal? (entry-parent-id report-entry) "u1")))
      ) ;when
    ) ;let*
    (rmtree dir #t)
  ) ;let*
) ;let

(check-report)
