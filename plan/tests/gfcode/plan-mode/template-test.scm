;; template
;; 验证规划模板查找、提示词及预览到执行的状态切换。
;;
;; 语法
;; ----
;; (check-templates cwd config)
;;
;; 参数
;; ----
;; cwd 为临时项目目录，config 为 GF_CONFIG_DIR 指向的临时用户配置目录。
;;
;; 返回值
;; ----
;; 只在规划态使用首份有效模板，缺失、空白或不可读时逐级回退。
;; 预览保留生成的全文，执行提示词只使用编号步骤，不注入模板。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (scheme process-context)
  (liii check)
  (only (liii os) putenv unsetenv)
  (liii path)
  (only (liii shutil) rmtree)
  (liii string)
  (liii uuid)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (check-templates cwd config)
  (define project-dir (path-join cwd ".gf" "agent"))
  (define project-file (path-join project-dir "plan.md"))
  (define user-file (path-join config "plan.md"))
  (define user "## User template\nDescribe the goal.")
  (define project
    "## 项目目标\n说明预期行为。\n\nPlan:\n1. 具体步骤"
  ) ;define
  (define result
    "## 项目目标\n支持中文。\n\nPlan:\n1. 读取配置\n2. 验证回退"
  ) ;define
  (define preview #f)
  (define (ui key . args)
    (case key
     ((preview) (set! preview (cadr args)) #t)
     ((custom) (and (equal? (car args) "questionnaire") #(0)))
     (else #f)
    ) ;case
  ) ;define
  (define extra
    (list (cons 'branch-entries (lambda () '()))
      (cons 'get-active-tools (lambda () '("read" "question")))
      (cons 'set-active-tools! (lambda args #t))
      (cons 'append-state! (lambda args #t))
      (cons 'send-message! (lambda args #t))
      (cons 'ui ui)
    ) ;list
  ) ;define
  (define handler
    (make-plan-session (make-extension-context :cwd (path->string cwd) :extra extra)
      #f
    ) ;make-plan-session
  ) ;define
  (define (prompt)
    (cdr
      (assq 'system-prompt (handler 'before_agent_start '((system-prompt
                                                            . "base"))))
    ) ;cdr
  ) ;define

  (path-mkdir project-dir :parents #t)
  (path-mkdir config)
  (handler 'toggle '())
  (let ((plain (prompt)))
    (check (string-contains? plain "<plan-template>") => #f)
    (check (string-contains? plain "Finish with Plan:") => #t)
    (path-write-text user-file " \t\n")
    (check (prompt) => plain)
  ) ;let

  (path-write-text user-file user)
  (let ((fallback (prompt)))
    (check (string-contains? fallback user) => #t)
    (path-mkdir project-file)
    (check (prompt) => fallback)
    (path-rmdir project-file)
    (path-write-text project-file "")
    (check (prompt) => fallback)
    (path-write-text project-file " \n\t")
    (check (prompt) => fallback)
  ) ;let

  (path-write-text project-file project)
  (let ((planning (prompt)))
    (check (string-contains? planning project) => #t)
    (check (string-contains? planning user) => #f)
    (check (string-contains? planning "natural language and structure") => #t)
    (check (string-contains? planning "never modify files") => #t)
    (check (string-contains? planning "Use question") => #t)
    (check (string-contains? planning
             "Finish with Plan: on its own line and numbered steps."
           ) ;string-contains?
      =>
      #t
    ) ;check
  ) ;let

  (handler 'toggle "--quit")
  (check (prompt) => "base")
  (handler 'toggle '())
  (handler 'agent_end
    (list
      (cons 'messages (list (pi-assistant-message (list (pi-text-block result)))))
    ) ;list
  ) ;handler
  (check preview => (string-split result "\n"))
  (let ((executing (prompt)))
    (check (string-contains? executing "<plan-template>") => #f)
    (check (string-contains? executing "项目目标") => #f)
    (check (string-contains? executing user) => #f)
    (check (string-contains? executing "1. ☐ 读取配置\n2. ☐ 验证回退")
      =>
      #t
    ) ;check
  ) ;let
) ;define

(let ((template (path-read-text (path-join ".." ".gf" "agent" "plan.md"))))
  (check (string-contains? template "gh pr") => #t)
  (check (string-contains? template "持续跟进 CI") => #t)
  (check (string-contains? template "除非用户明确要求不提交") => #t)
) ;let

(let* ((root (path-join (path-temp-dir) (uuid4)))
       (config (path-join root "user"))
       (saved (get-environment-variable "GF_CONFIG_DIR"))
      ) ;
  (dynamic-wind (lambda () (putenv "GF_CONFIG_DIR" (path->string config)))
    (lambda () (check-templates (path-join root "project") config))
    (lambda ()
      (if saved (putenv "GF_CONFIG_DIR" saved) (unsetenv "GF_CONFIG_DIR"))
      (rmtree (path->string root) #t)
    ) ;lambda
  ) ;dynamic-wind
) ;let*

(check-report)
