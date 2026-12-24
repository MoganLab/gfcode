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
;; /plan 命令只支持 --auto（切换到自动规划态）、--quit（退出规划阶段）与
;; --do（预览已保存计划）三个独立选项，附加正文或未知参数报错且无副作用。
;; 默认（不传 --plan）
;; 保持普通对话；--plan 进入手动规划态（预览与决策菜单）；--plan --auto 进入
;; 自动规划态（跳过预览与决策菜单直接执行）。单独使用 --auto 抛 pi-arg-error。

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

;; /plan 严格参数经扩展入口贯通到会话 toggle 事件：
;; 加载真实 index.scm 后触发 session_start 创建会话，
;; 再以 /plan 命令 handler 携带正文调用，验证报错且不进入规划态、不发送消息。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (active '("edit" "read" "extra"))
       (user-sends '())
       (notice #f)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message!
             (lambda args (set! user-sends (append user-sends (list (car args)))))
           ) ;cons
           (cons 'ui
             (lambda (key . args)
               (case key
                ((notify) (set! notice (car args)) #f)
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
  (check-true (extension-command-def? command))
  ;; session_start 创建绑定到 ctx 的规划会话（flag 为 #f，保持 normal 态）
  (pi-emit! ctx 'session_start (list (cons 'session-id #f)))
  (check-true (equal? active '("edit" "read" "extra")))
  ;; 以正文调用 /plan：报错，不进入规划态、不发送消息
  ((extension-command-def-handler command)
   "分析登录流程"
   (list (cons 'extension-context ctx))
  ) ;
  (check-true (equal? active '("edit" "read" "extra")))
  (check user-sends => '())
  (check-true (string-contains? notice "Unknown /plan argument"))
  ;; 无参数 /plan 进入规划态
  ((extension-command-def-handler command)
   ""
   (list (cons 'extension-context ctx))
  ) ;
  (check-true (equal? active '("edit" "read")))
  (check user-sends => '())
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
  ;; 仅 --plan：通过（手动规划态）
  (check (run-validator (list (cons 'plan #t))) => #t)
  ;; 仅 --auto：抛 pi-arg-error
  (check-catch 'pi-arg-error (run-validator (list (cons 'auto #t))))
  ;; --review --auto：自动修复审查，校验通过
  (check (run-validator (list (cons 'code-review #t) (cons 'auto #t))) => #t)
  (check-catch 'pi-arg-error
    (run-validator (list (cons 'plan #t) (cons 'code-review #t) (cons 'auto #t)))
  ) ;check-catch
  ;; 两者都关闭：通过
  (check (run-validator '()) => #t)
) ;let*

;; 配置增强器：--plan 置手动规划，--plan --auto 置自动规划，无参数不规划。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (augmenters (extension-registry-augmenters-list reg))
       (probe
         (lambda (parsed cfg)
           ;; 增强器不抛错且返回 cfg 即可，flag/auto 由 session_start 体现
           (for-each (lambda (aug) (aug cfg parsed)) augmenters)
           #t
         ) ;lambda
       ) ;probe
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; 仅 --plan：手动规划
  (check (probe (list (cons 'plan #t)) '()) => #t)
  ;; --plan --auto：自动规划
  (check (probe (list (cons 'plan #t) (cons 'auto #t)) '()) => #t)
  ;; 默认无参数：普通对话
  (check (probe '() '()) => #t)
) ;let*

;; /plan --auto 在自动规划态下校验：附加正文报错，生成计划后仍跳过预览与问卷直接执行。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (active '("edit" "read" "extra" "question"))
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
                ((custom)
                 (when (equal? (car args) "questionnaire")
                   (set! questionnaires (+ questionnaires 1))
                   #(0)
                 ) ;when
                ) ;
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
  ;; /plan --auto 实现登录：附加正文报错，--auto 不生效、不发送消息
  ;; （会话已由 --plan --auto 启动为自动规划态，此处 toggle 仅校验参数）
  ((extension-command-def-handler command)
   "--auto 实现登录"
   (list (cons 'extension-context ctx))
  ) ;
  (check user-sends => '())
  ;; 自动模式进入规划态时排除 question
  (check (member "question" active) => #f)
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

;; --plan：手动规划态，进入规划态保留 question，生成有效计划后
;; 走预览与决策问卷（选 Execute 索引 0 直接执行）。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (active '("edit" "read" "extra" "question"))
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
                ((custom)
                 (equal? (car args) "questionnaire")
                 (set! questionnaires (+ questionnaires 1))
                 #(0)
                ) ;
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (ctx (make-extension-context :extra extra :registry reg :has-ui #t))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; 仅 --plan：增强器置 flag #t、auto #f，进入手动规划态保留 question
  (for-each
    (lambda (aug) (aug '() (list (cons 'plan #t))))
    (extension-registry-augmenters-list reg)
  ) ;for-each
  (pi-emit! ctx 'session_start (list (cons 'session-id #f)))
  (check (member "question" active) => '("question"))
  ;; 生成有效计划后预览并弹问卷（选 Execute 直接执行）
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
  (check sends => '("plan-todo-list" "plan-mode-execute"))
) ;let*

;; 默认不传 --plan：不进入规划态，保留全部工具与无 plan-mode 状态栏。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (active '("edit" "read" "extra" "question"))
       (statuses '())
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
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; 无参数：增强器置 flag #f，不进入规划态
  (for-each (lambda (aug) (aug '() '())) (extension-registry-augmenters-list reg))
  (pi-emit! ctx 'session_start (list (cons 'session-id #f)))
  (check active => '("edit" "read" "extra" "question"))
  (check (assoc "plan-mode" statuses) => #f)
) ;let*

(check-report)
