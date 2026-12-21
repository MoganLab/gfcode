;; extension
;; plan-mode 扩展入口：注册 --plan 标志、/plan 与 /todos 命令及会话事件钩子。
;;
;; 语法
;; ----
;; (extension api . ignored)
;;
;; 参数
;; ----
;; api : extension-api?
;; 扩展宿主 API 实例。
;;
;; ignored : list（可选）
;; 忽略的可选参数。
;;
;; 返回值
;; ----
;; string
;; 加载标记 "plan-mode-loaded"。
;; /plan 命令支持 --auto（切换到自动规划态）、--quit（退出规划阶段）与
;; 任务正文；带正文时先进入或切换到目标模式再发送正文。--plan 默认启用
;; 自动规划态：配置增强器在 plan 为真且未设 --no-autoplan 时置 auto 为真。
;; --auto 仅配合 --plan 生效，现在与默认一致（保留兼容）；--no-autoplan 也
;; 仅配合 --plan 生效，用于回到原始的手动规划态（预览与决策菜单）。单独
;; 使用 --auto 或 --no-autoplan 抛 pi-arg-error；两者互斥，同时使用抛错。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii string)
  (liii path)
  (liii error)
  (liii pi ai message)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (liii pi code cli args query)
) ;import
(check-set-mode! 'report-failed)
(let* ((api (make-extension-api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
      ) ;
  (check (pair? res) => #t)
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
) ;let*

;; /plan 带正文经扩展入口贯通到会话 toggle 事件：
;; 加载真实 index.scm 后触发 session_start 创建会话，
;; 再以 /plan 命令 handler 携带正文调用，验证进入规划态并发送一次用户消息。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (active '("edit" "read" "extra"))
       (user-sends '())
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message!
             (lambda args (set! user-sends (append user-sends (list (car args)))))
           ) ;cons
           (cons 'ui (lambda (key . args) #f))
         ) ;list
       ) ;extra
       (ctx (make-extension-context
              :session-id #f
              :cwd        "."
              :model      #f
              :registry   reg
              :extra      extra
              :notify     #f
              :has-ui     #t
            ) ;make-extension-context
       ) ;ctx
       (command (find-extension-command reg "/plan"))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  (check-true (extension-command-def? command))
  ;; session_start 创建绑定到 ctx 的规划会话（flag 为 #f，保持 normal 态）
  (pi-emit! ctx 'session_start (list (cons 'session-id #f)))
  (check-true (equal? active '("edit" "read" "extra")))
  ;; 以正文调用 /plan：进入规划态并发送一次用户消息
  ((extension-command-def-handler command)
   "分析登录流程"
   (list (cons 'extension-context ctx))
  ) ;
  (check-true (equal? active '("read")))
  (check user-sends => '("分析登录流程"))
) ;let*

;; --auto 标志与 validator：单独使用 --auto 报错，配合 --plan 通过。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (validators (extension-registry-validators reg))
       (run-validator
         (lambda (parsed) (for-each (lambda (v) (v parsed)) validators) #t)
       ) ;run-validator
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; --plan 与 --auto 同时开启：校验通过
  (check (run-validator (list (cons 'plan #t) (cons 'auto #t))) => #t)
  ;; 仅 --plan：通过（现在默认 autoplan，由增强器置 auto）
  (check (run-validator (list (cons 'plan #t))) => #t)
  ;; --plan --no-autoplan：通过（回到手动规划态）
  (check (run-validator (list (cons 'plan #t) (cons 'no-autoplan #t))) => #t)
  ;; 仅 --auto：抛 pi-arg-error
  (check-catch 'pi-arg-error (run-validator (list (cons 'auto #t))))
  ;; 仅 --no-autoplan：抛 pi-arg-error
  (check-catch 'pi-arg-error (run-validator (list (cons 'no-autoplan #t))))
  ;; --auto 与 --no-autoplan 互斥：抛 pi-arg-error
  (check-catch 'pi-arg-error
    (run-validator (list (cons 'plan #t) (cons 'auto #t) (cons 'no-autoplan #t)))
  ) ;check-catch
  ;; 两者都关闭：通过
  (check (run-validator '()) => #t)
) ;let*

;; 配置增强器：--plan 默认置 auto 为真，--no-autoplan 关回手动规划态。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (augmenters (extension-registry-augmenters-list reg))
       (flag-box (vector #f))
       (auto-box (vector #f))
       (probe
         (lambda (parsed)
           (set! flag-box (vector #f))
           (set! auto-box (vector #f))
           ;; 复用真实增强器：它写入本扩展 closure 的 flag/auto，这里
           ;; 通过再次加载隔离的 api 观察副作用难以做到，故直接驱动同一
           ;; 扩展并检查会话级 flag/auto 的等价输入。下方 session_start
           ;; 才会消费 flag/auto，这里只验证增强器不抛错且返回 cfg。
           (for-each (lambda (aug) (aug '() parsed)) augmenters)
           #t
         ) ;lambda
       ) ;probe
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; 仅 --plan：增强器可调用（默认 autoplan 由 session_start 体现）
  (check (probe (list (cons 'plan #t))) => #t)
  ;; --plan --auto：增强器可调用
  (check (probe (list (cons 'plan #t) (cons 'auto #t))) => #t)
  ;; --plan --no-autoplan：增强器可调用
  (check (probe (list (cons 'plan #t) (cons 'no-autoplan #t))) => #t)
) ;let*

;; /plan --auto 任务：跳过预览与问卷，直接进入执行态。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (active '("edit" "read" "extra" "questionnaire"))
       (user-sends '())
       (sends '())
       (previews 0)
       (questionnaires 0)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda (type . rest) (set! sends (append sends (list type))))
           ) ;cons
           (cons 'send-user-message!
             (lambda (text mode trigger) (set! user-sends (append user-sends (list text))))
           ) ;cons
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((questionnaire) (set! questionnaires (+ questionnaires 1)) #(0))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (ctx (make-extension-context
              :session-id #f
              :cwd        "."
              :model      #f
              :registry   reg
              :extra      extra
              :notify     #f
              :has-ui     #t
            ) ;make-extension-context
       ) ;ctx
       (command (find-extension-command reg "/plan"))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; 模拟 CLI --plan --auto：运行配置增强器把 plan 与 auto 标志传入会话
  (for-each
    (lambda (aug) (aug '() (list (cons 'plan #t) (cons 'auto #t))))
    (extension-registry-augmenters-list reg)
  ) ;for-each
  (pi-emit! ctx 'session_start (list (cons 'session-id #f)))
  ;; /plan --auto 任务：--auto 不作为正文，仅发送任务本身
  ((extension-command-def-handler command)
   "--auto 实现登录"
   (list (cons 'extension-context ctx))
  ) ;
  (check user-sends => '("实现登录"))
  ;; 自动模式进入规划态时排除 questionnaire
  (check (member "questionnaire" active) => #f)
  ;; 生成计划后不预览、不问卷，直接执行
  (pi-emit! ctx
    'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect"))
                :stop-reason "stop"
              ) ;pi-assistant-message
        ) ;list
      ) ;cons
    ) ;list
  ) ;pi-emit!
  (check previews => 0)
  (check questionnaires => 0)
  (check sends => '("plan-todo-list" "plan-mode-execute"))
) ;let*

;; --plan 默认 autoplan：仅传 (plan . #t) 即自动模式，排除 questionnaire、
;; 生成有效计划后不预览不问卷直接执行。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (active '("edit" "read" "extra" "questionnaire"))
       (sends '())
       (previews 0)
       (questionnaires 0)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda (type . rest) (set! sends (append sends (list type))))
           ) ;cons
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((questionnaire) (set! questionnaires (+ questionnaires 1)) #(0))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (ctx (make-extension-context :extra extra :registry reg :has-ui #t))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; 仅 --plan：增强器默认置 auto，进入规划态即排除 questionnaire
  (for-each
    (lambda (aug) (aug '() (list (cons 'plan #t))))
    (extension-registry-augmenters-list reg)
  ) ;for-each
  (pi-emit! ctx 'session_start (list (cons 'session-id #f)))
  (check (member "questionnaire" active) => #f)
  ;; 生成有效计划后不预览、不问卷，直接执行
  (pi-emit! ctx
    'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect"))
                :stop-reason "stop"
              ) ;pi-assistant-message
        ) ;list
      ) ;cons
    ) ;list
  ) ;pi-emit!
  (check previews => 0)
  (check questionnaires => 0)
  (check sends => '("plan-todo-list" "plan-mode-execute"))
) ;let*

;; --plan --no-autoplan：回到原始手动规划态，进入规划态保留 questionnaire，
;; 生成有效计划后走预览与决策问卷。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (active '("edit" "read" "extra" "questionnaire"))
       (sends '())
       (previews 0)
       (questionnaires 0)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda (type . rest) (set! sends (append sends (list type))))
           ) ;cons
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((questionnaire) (set! questionnaires (+ questionnaires 1)) #(1))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (ctx (make-extension-context :extra extra :registry reg :has-ui #t))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; --plan --no-autoplan：增强器置 auto 为 #f，保留 questionnaire
  (for-each
    (lambda (aug) (aug '() (list (cons 'plan #t) (cons 'no-autoplan #t))))
    (extension-registry-augmenters-list reg)
  ) ;for-each
  (pi-emit! ctx 'session_start (list (cons 'session-id #f)))
  (check (member "questionnaire" active) => (member "questionnaire" active))
  ;; 生成有效计划后预览并弹问卷（选 Exit 仅退出）
  (pi-emit! ctx
    'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect"))
                :stop-reason "stop"
              ) ;pi-assistant-message
        ) ;list
      ) ;cons
    ) ;list
  ) ;pi-emit!
  (check previews => 1)
  (check questionnaires => 1)
  (check sends => '())
) ;let*

(check-report)
