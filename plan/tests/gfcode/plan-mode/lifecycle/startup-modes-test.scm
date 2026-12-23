;; startup-modes
;; gf pi 的显式规划启动方式与默认普通对话启动经真实 index.scm 的配置增强器与
;; session_start 贯通，验证 make-plan-session 的 flag/auto 参数随 CLI 参数变化。
;;
;; 语法
;; ----
;; (run-start parsed cfg) -> unspecified
;;
;; 参数
;; ----
;; parsed : alist 模拟 parse-pi-args 的解析结果，含 plan、auto、continue 等。
;; cfg : alist 传给配置增强器的配置。
;;
;; 返回值
;; ----
;; 默认新建会话（无 plan/auto）：普通对话态，保留 question、无 plan-mode 状态栏。
;; --plan：手动规划态，保留 question、状态栏显示 plan。
;; --plan --auto：自动规划态，排除 question、状态栏显示 autoplan。
;; 恢复会话（--continue，无 plan）：普通对话态，不自动规划。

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
       (active '("edit" "read" "extra" "question"))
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
       (reset (lambda ()
                (set! active '("edit" "read" "extra" "question"))
                (set! statuses '())
              ) ;lambda
       ) ;reset
      ) ;
  ;; 默认新建会话：普通对话态，保留 question、无 plan-mode 状态栏
  (run-start '() '())
  (check active => '("edit" "read" "extra" "question"))
  (check (assoc "plan-mode" statuses) => #f)
  ;; --plan：手动规划态，保留 question、状态栏 plan
  (reset)
  (run-start (list (cons 'plan #t)) '())
  (check (member "question" active) => '("question"))
  (check-true
    (string-prefix? "📝 plan" (cdr (assoc "plan-mode" (reverse statuses))))
  ) ;check-true
  ;; --plan --auto：自动规划态，排除 question、状态栏 autoplan
  (reset)
  (run-start (list (cons 'plan #t) (cons 'auto #t)) '())
  (check (member "question" active) => #f)
  (check-true
    (string-prefix? "📝 plan --auto" (cdr (assoc "plan-mode" (reverse statuses))))
  ) ;check-true
  ;; 恢复会话（--continue，无 --plan）：普通对话态，不自动规划
  (reset)
  (run-start (list (cons 'continue #t)) '())
  (check active => '("edit" "read" "extra" "question"))
  (check (assoc "plan-mode" statuses) => #f)
) ;let*

(check-report)
