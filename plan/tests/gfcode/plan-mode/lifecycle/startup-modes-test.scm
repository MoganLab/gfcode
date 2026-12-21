;; startup-modes
;; gf pi 的四种启动方式经真实 index.scm 的配置增强器与 session_start 贯通，
;; 验证 make-plan-session 的 flag/auto 参数随 CLI 默认值变化。
;;
;; 语法
;; ----
;; (run-start parsed) -> unspecified
;;
;; 参数
;; ----
;; parsed : alist 模拟 parse-pi-args 的解析结果，含 plan、auto、no-autoplan 等。
;;
;; 返回值
;; ----
;; 仅 --plan：手动规划态，保留 questionnaire、状态栏显示 plan。
;; --plan --auto：自动规划态，排除 questionnaire、状态栏显示 autoplan。
;; --no-autoplan：普通对话态，不进入规划态。
;; 默认新建 TUI 会话（无 plan/no-autoplan）：自动规划态，状态栏 autoplan。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii cmark text)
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
         (lambda (parsed cfg)
           (for-each (lambda (aug) (aug cfg parsed))
             (extension-registry-augmenters-list reg)
           ) ;for-each
           (pi-emit! ctx 'session_start (list (cons 'session-id #f)))
         ) ;lambda
       ) ;run-start
       (tui-cfg '((tui? . #t)))
       (non-tui-cfg '((tui? . #f)))
       (reset (lambda ()
                (set! active '("edit" "read" "extra" "questionnaire"))
                (set! statuses '())
              ) ;lambda
       ) ;reset
      ) ;
  ;; 默认新建 TUI 会话：自动规划态，排除 questionnaire、状态栏 autoplan
  (run-start '() tui-cfg)
  (check (member "questionnaire" active) => #f)
  (check-true
    (string-prefix? "📝 autoplan" (cdr (assoc "plan-mode" (reverse statuses))))
  ) ;check-true
  ;; --plan：手动规划态，保留 questionnaire、状态栏 plan
  (reset)
  (run-start (list (cons 'plan #t)) tui-cfg)
  (check (member "questionnaire" active) => '("questionnaire"))
  (check-true
    (string-prefix? "📝 plan" (cdr (assoc "plan-mode" (reverse statuses))))
  ) ;check-true
  ;; --plan --auto：自动规划态，排除 questionnaire、状态栏 autoplan
  (reset)
  (run-start (list (cons 'plan #t) (cons 'auto #t)) tui-cfg)
  (check (member "questionnaire" active) => #f)
  (check-true
    (string-prefix? "📝 autoplan" (cdr (assoc "plan-mode" (reverse statuses))))
  ) ;check-true
  ;; --no-autoplan：普通对话态，不进入规划态、无状态栏
  (reset)
  (run-start (list (cons 'no-autoplan #t)) tui-cfg)
  (check (member "questionnaire" active) => '("questionnaire"))
  (check (assoc "plan-mode" statuses) => #f)
  ;; 非交互模式默认不自动规划：保留全部工具、无状态栏
  (reset)
  (run-start '() non-tui-cfg)
  (check (member "questionnaire" active) => '("questionnaire"))
  (check (assoc "plan-mode" statuses) => #f)
  ;; 恢复会话（--continue）不自动规划
  (reset)
  (run-start (list (cons 'continue #t)) tui-cfg)
  (check (member "questionnaire" active) => '("questionnaire"))
  (check (assoc "plan-mode" statuses) => #f)
) ;let*

(check-report)
