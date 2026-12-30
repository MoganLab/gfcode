;; pi-code-review-command 手动修复 Todo 接入
;; 验证自定义选择、发送时机、错误清理和扩展生命周期监听。
;;
;; 语法
;; ----
;; 运行本测试文件。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 全部断言通过。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode code-review index)
  (gfcode code-review interactive)
  (gfcode code-review parse)
  (gfcode code-review result)
) ;import

(check-set-mode! 'report-failed)

(define findings
  (list (make-pi-review-finding "CRITICAL" "a.scm" 1 "c1" "m1" #f)
    (make-pi-review-finding "HIGH" "b.scm" 2 "c3" "m3" #f)
    (make-pi-review-finding "MEDIUM" "c.scm" 3 "c5" "m5" #f)
  ) ;list
) ;define

(define (json-body)
  "{\"findings\":[{\"severity\":\"CRITICAL\",\"file\":\"a.scm\",\"line\":1,\"category\":\"c1\",\"message\":\"m1\"},{\"severity\":\"HIGH\",\"file\":\"b.scm\",\"line\":2,\"category\":\"c3\",\"message\":\"m3\"},{\"severity\":\"MEDIUM\",\"file\":\"c.scm\",\"line\":3,\"category\":\"c5\",\"message\":\"m5\"}]}"
) ;define

(define (make-host sent-input? send-ret . select-override)
  (let ((events '()) (send-args #f))
    (define ui
      (lambda (key a . rest)
        (let ((b (and (pair? rest) (car rest))))
          (case key
           ((preview) #t)
           ((select) (if (pair? select-override) (car select-override) "自定义修复"))
           ((editor) (or sent-input? "1,3"))
           (else
             (set! events (append events (list (list key a b))))
             #t
           ) ;else
          ) ;case
        ) ;let
      ) ;lambda
    ) ;define
    (list
      (cons 'ctx
        (make-extension-context
          :extra
          (list (cons 'ui ui)
            (cons 'send-user-message!
              (lambda (text . opts)
                (set! send-args (cons text opts))
                (when (eq? send-ret 'throw)
                  (error 'send-failed "boom")
                ) ;when
                send-ret
              ) ;lambda
            ) ;cons
          ) ;list
        ) ;make-extension-context
      ) ;cons
      (cons 'events (lambda () events))
      (cons 'send-args (lambda () send-args))
    ) ;list
  ) ;let
) ;define

(define (run-present host)
  (let* ((request
           (pi-code-review-command "a.scm"
             (list (cons 'extension-context (cdr (assq 'ctx host))))
             :prepare
             (lambda (parsed cfg) (make-review-session-request #f #f "p" #f #f #f '() '()))
           ) ;pi-code-review-command
         ) ;request
         (result
          ((review-session-request-on-finish request)
           (list
             (pi-assistant-message (list (pi-text-block (json-body))) :stop-reason "stop")
           ) ;list
          ) ;
         ) ;result
        ) ;
    ((review-ok-present result) findings)
  ) ;let*
) ;define

(define (session-events ctx events)
  ;; 用 ctx 自带 registry 派发，模拟 index.scm 挂载到同一 registry
  (for-each (lambda (e) (pi-emit! ctx (car e) (cdr e))) events)
) ;define

;; 1. 正常发送后创建 Todo，且 /review present 返回时不提前结算
(let* ((host (make-host "1,3" 123))
       (ctx (cdr (assq 'ctx host)))
       (reg (extension-context-registry ctx))
       (api (make-extension-api :registry reg))
      ) ;
  (extension api)
  (pi-emit! ctx 'session_start '((session-id . #f)))
  (run-present host)
  (let ((args ((cdr (assq 'send-args host)))))
    (check (cdr args) => '(follow-up #t))
    (check-true (string-contains? (car args) "[FIX:"))
    (check-true (string-contains? (car args) "m5"))
  ) ;let
  (let ((evs ((cdr (assq 'events host)))))
    (check-true
      (any
        (lambda (e)
          (and (eq? (car e) 'widget) (equal? (cadr e) "review-fix") (pair? (caddr e)))
        ) ;lambda
        evs
      ) ;any
    ) ;check-true
    (check-false
      (any (lambda (e) (eq? (car e) 'notify)) evs)
    ) ;check-false
  ) ;let
  ;; 模拟 follow-up 真正结束
  (pi-emit! ctx
    'agent_end
    (list (cons 'messages
            (list (pi-assistant-message "[FIX:1:FIXED]" :stop-reason "stop"))
          ) ;cons
    ) ;list
  ) ;pi-emit!
  (check-true
    (any
      (lambda (e)
        (and (eq? (car e) 'widget) (equal? (cadr e) "review-fix") (eq? (caddr e) #f))
      ) ;lambda
      ((cdr (assq 'events host)))
    ) ;any
  ) ;check-true
) ;let*

;; 2. send-user-message! 返回 #f（--no-session 可能如此）仍视为成功入队
(let* ((host (make-host "3" #f)) (ctx (cdr (assq 'ctx host))))
  (extension (make-extension-api :registry (extension-context-registry ctx)))
  (run-present host)
  (check-true
    (pair? ((cdr (assq 'send-args host))))
  ) ;check-true
  (check-true
    (any
      (lambda (e)
        (and (eq? (car e) 'status)
          (equal? (cadr e) "review-fix")
          (equal? (caddr e) "🔧 Fix 0/1")
        ) ;and
      ) ;lambda
      ((cdr (assq 'events host)))
    ) ;any
  ) ;check-true
) ;let*

;; 3. 取消预览（未选择修复）不创建 Todo
(let ((host (make-host #f #f)))
  (let* ((raw-ctx (cdr (assq 'ctx host)))
         (extra (extension-context-extra raw-ctx))
         (new-ui (lambda (k a . rest) (if (eq? k 'preview) #f #f)))
        ) ;
    (let* ((ctx
             (make-extension-context
               :extra
               (list (cons 'ui new-ui)
                 (cons 'send-user-message! (cdr (assq 'send-user-message! extra)))
               ) ;list
             ) ;make-extension-context
           ) ;ctx
           (req (pi-code-review-command "a.scm"
                  (list (cons 'extension-context ctx))
                  :prepare
                  (lambda (p c) (make-review-session-request #f #f "p" #f #f #f '() '()))
                ) ;pi-code-review-command
           ) ;req
           (res
            ((review-session-request-on-finish req)
             (list
               (pi-assistant-message (list (pi-text-block (json-body))) :stop-reason "stop")
             ) ;list
            ) ;
           ) ;res
          ) ;
      ((review-ok-present res) findings)
      (check ((cdr (assq 'send-args host))) => #f)
    ) ;let*
  ) ;let*
) ;let

;; 4. 主动选择「不修复，结束审阅」不发送消息、不创建 Fix Todo
(let* ((host (make-host "1" #t "不修复，结束审阅"))
       (ctx (cdr (assq 'ctx host)))
      ) ;
  (extension (make-extension-api :registry (extension-context-registry ctx)))
  (pi-emit! ctx 'session_start '())
  (run-present host)
  (check ((cdr (assq 'send-args host))) => #f)
  (check-false
    (any
      (lambda (e)
        (and (eq? (car e) 'widget) (equal? (cadr e) "review-fix") (pair? (caddr e)))
      ) ;lambda
      ((cdr (assq 'events host)))
    ) ;any
  ) ;check-false
) ;let*

;; 5. 发送异常时清理 Todo 并把错误交给外层
(let* ((host (make-host "1" 'throw)) (ctx (cdr (assq 'ctx host))))
  (extension (make-extension-api :registry (extension-context-registry ctx)))
  (pi-emit! ctx 'session_start '())
  (check-catch 'send-failed (run-present host))
  (check-true
    (any
      (lambda (e)
        (and (eq? (car e) 'widget) (equal? (cadr e) "review-fix") (eq? (caddr e) #f))
      ) ;lambda
      ((cdr (assq 'events host)))
    ) ;any
  ) ;check-true
) ;let*

(check-report)
