;; run-code-review-auto
;; 不注入 run-review / run-fix 替身，验证默认会话执行器驱动的审查与修复：
;; 审查请求收到 review system-prompt，修复请求不继承审查 system-prompt。
;;
;; 语法
;; ----
;; (run-code-review-auto parsed cfg)
;;
;; 参数
;; ----
;; parsed : alist?
;; 审查参数。
;; cfg : alist?
;; 含假模型 request-fn 的运行配置。
;;
;; 返回值
;; ----
;; integer?
;; 收敛返回 0。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (only (liii os) getcwd chdir)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii pi ai message)
  (liii pi ai abort)
  (liii pi code core tools bash)
  (gfcode code-review flow)
) ;import

(check-set-mode! 'report-failed)

(define dir (path->string (path-join (path-temp-dir) (uuid4))))
(path-mkdir dir :parents #t :exist-ok #t)
(path-write-text (path-join dir "a.scm") "(define x 1)\n")
(pi-execute-bash (list (cons "command"
                         (string-append "cd \""
                           dir
                           "\" && git init -b main && git config user.email a@b && git config user.name t && git add a.scm && git commit -m base"
                         ) ;string-append
                       ) ;cons
                 ) ;list
  :timeout 30
) ;pi-execute-bash
(path-write-text (path-join dir "a.scm") "(define x 2)\n")

(define orig-cwd (getcwd))
(chdir dir)

(define calls '())

(define review-prompts '())

(define (fake-request provider cfg msgs sp tools emit timeout)
  (let* ((sys (if (string? sp) sp (object->string sp)))
         (is-review (string-contains? sys "You are a code reviewer"))
        ) ;
    (set! calls (append calls (list (if is-review 'review 'fix))))
    (when is-review
      (let ((user-text
              (and (pair? msgs)
                (let ((u (filter pi-user-message? msgs)))
                  (and (pair? u) (pi-user-message-content (car (reverse u))))
                ) ;let
              ) ;and
            ) ;user-text
           ) ;
        (when user-text
          (set! review-prompts (cons user-text review-prompts))
        ) ;when
      ) ;let
    ) ;when
    (pi-assistant-message
      (list
        (pi-text-block
          (if is-review
            (if (= (length calls) 3)
              "{\"findings\":[]}"
              "{\"findings\":[{\"severity\":\"HIGH\",\"file\":\"a.scm\",\"line\":1,\"category\":\"bug\",\"message\":\"x\"}]}"
            ) ;if
            "fixed in commit 123"
          ) ;if
        ) ;pi-text-block
      ) ;list
      :stop-reason "stop"
      :provider    "stub"
      :model       "stub-model"
    ) ;pi-assistant-message
  ) ;let*
) ;define

(define reports '())
(pi-abort-reset!)
(let ((code
        (run-code-review-auto '((messages)
                                (review-ref . "main")
                                (staged . #f)
                                (code-review . #t)
                                (no-skills . #t))
          (list '(provider . "stub")
            '(model-id . "stub-model")
            '(api-key . "k")
            (cons 'config-dir dir)
            (cons 'agent-dir dir)
            (cons 'tools '())
            (cons 'request-fn fake-request)
          ) ;list
          :report (lambda (kind payload) (set! reports (cons kind reports)))
        ) ;run-code-review-auto
      ) ;code
     ) ;
  (chdir orig-cwd)
  (check code => 0)
  (check calls => '(review fix review))
  (check (pair? (member 'review (reverse reports))) => #t)
  ;; 自动复审保持 Diff Review 模式：两轮审查提示词都只审查本次变更，
  ;; 不退化为把首轮变更文件当成显式文件来审查完整文件。
  (check (length review-prompts) => 2)
  (for-each (lambda (p)
              (check-true (string-contains? p "Review the changes introduced by the following Git diff")
              ) ;check-true
              (check-true (string-contains? p "## Diff to Review"))
              (check-false (string-contains? p "## Files to Review"))
            ) ;lambda
    (reverse review-prompts)
  ) ;for-each
) ;let

(rmtree dir #t)
(pi-abort-reset!)

(check-report)
