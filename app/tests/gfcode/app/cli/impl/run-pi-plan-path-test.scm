;; run-pi-plan-path
;; gf pi --plan --path xxx.md 回归：--path 取值参数进入 plan-path 字段，
;; 不混入任务正文 messages；任务正文仍只发送一次。
;;
;; 语法
;; ----
;; (parse-pi-args argv)
;;
;; 参数
;; ----
;; argv : list 不含可执行文件名称的字符串参数列表。
;;
;; 返回值
;; ----
;; alist 解析后的参数字典。--path 取值落入 plan-path；位置参数落入 messages。
;; --plan --path docs/plan.md 任务：plan-path 为 docs/plan.md，messages 只含任务。
;; --plan --path plan.md 不带正文：plan-path 为 plan.md，messages 为空。

(set! *load-path*
  (append '("../code" "../agent" "../ai" "../../code" "../../agent" "../../ai")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii path)
  (liii sys)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (liii pi code cli args)
  (liii pi code cli args query)
) ;import
(check-set-mode! 'report-failed)

(let* ((repo-root
         (let loop
           ((p (path-parent (path (library-file)))) (n 0))
           (cond ((> n 8) #f)
                 ((path-file? (path-join p "gfproject.json")) (path->string p))
                 (else (loop (path-parent p) (+ n 1)))
           ) ;cond
         ) ;let
       ) ;repo-root
       (ext-path (path->string (path-join repo-root "plan" "gfcode" "plan-mode" "index.scm"))
       ) ;ext-path
       (api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension ext-path api))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  (with-extension-registry reg
    (lambda ()
      ;; --plan --path docs/plan.md 任务：路径进入 plan-path，任务进入 messages
      (let* ((parsed (parse-pi-args '("--plan" "--path" "docs/plan.md"
                                      "设计登录流程"))
             ) ;parsed
             (messages (pi-args-ref parsed 'messages))
            ) ;
        (check (pi-args-ref parsed 'plan-path) => "docs/plan.md")
        (check messages => '("设计登录流程"))
      ) ;let*
      ;; --plan --path plan.md 不带正文：路径解析，messages 为空
      (let ((parsed (parse-pi-args '("--plan" "--path" "plan.md"))))
        (check (pi-args-ref parsed 'plan-path) => "plan.md")
        (check (pi-args-ref parsed 'messages) => '())
      ) ;let
    ) ;lambda
  ) ;with-extension-registry
) ;let*

(check-report)
