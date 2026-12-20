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
;; /plan 命令携带正文时经 handler 贯通到会话 toggle 事件，进入规划态并发送正文。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii string)
  (liii path)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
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

(check-report)
