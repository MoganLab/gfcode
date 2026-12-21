;; default-autoplan
;; --plan 默认进入 autoplan，--plan --no-autoplan 回到手动规划态。
;; 经真实 index.scm 的配置增强器与 session_start 贯通，验证 make-plan-session
;; 的 auto 参数随 CLI 默认值变化。
;;
;; 语法
;; ----
;; (run-start parsed) -> unspecified
;;
;; 参数
;; ----
;; parsed : alist 模拟 parse-pi-args 的解析结果，含 plan 与可选 no-autoplan。
;;
;; 返回值
;; ----
;; 仅 --plan：默认 autoplan，进入规划态排除 questionnaire、状态栏显示 autoplan。
;; --plan --no-autoplan：回到手动规划态，保留 questionnaire、状态栏显示 plan。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (_ (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (statuses '())
       (active '("edit" "read" "extra" "questionnaire"))
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((status)
                 (set! statuses (append statuses (list (cons (car args) (cadr args)))))
                ) ;
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (ctx (make-extension-context :extra extra :registry reg :has-ui #t))
       (run-start
         (lambda (parsed)
           (for-each (lambda (aug) (aug '() parsed))
             (extension-registry-augmenters-list reg)
           ) ;for-each
           (pi-emit! ctx 'session_start (list (cons 'session-id #f)))
         ) ;lambda
       ) ;run-start
      ) ;
  ;; 仅 --plan：默认 autoplan，进入规划态排除 questionnaire、状态栏显示 autoplan
  (run-start (list (cons 'plan #t)))
  (check (member "questionnaire" active) => #f)
  (check (cdr (assoc "plan-mode" (reverse statuses))) => "📝 autoplan")
  ;; --plan --auto：与默认一致，仍为 autoplan
  (set! active '("edit" "read" "extra" "questionnaire"))
  (set! statuses '())
  (run-start (list (cons 'plan #t) (cons 'auto #t)))
  (check (member "questionnaire" active) => #f)
  (check (cdr (assoc "plan-mode" (reverse statuses))) => "📝 autoplan")
  ;; --plan --no-autoplan：回到手动规划态，保留 questionnaire、状态栏显示 plan
  (set! active '("edit" "read" "extra" "questionnaire"))
  (set! statuses '())
  (run-start (list (cons 'plan #t) (cons 'no-autoplan #t)))
  (check (member "questionnaire" active) => '("questionnaire"))
  (check (cdr (assoc "plan-mode" (reverse statuses))) => "📝 plan")
) ;let*

(check-report)
