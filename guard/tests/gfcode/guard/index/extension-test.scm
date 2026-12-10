;; extension
;; 注册 Guard 的 tool_call 监听器，按内置默认 policy 拦截危险命令。
;; 入口为包形式 (gfcode guard index)，对应 guard/gfcode/guard/index.scm。
;;
;; 语法
;; ----
;; (extension api . opt-context)
;;
;; 参数
;; ----
;; api : extension-api?
;; 扩展宿主 API 实例。
;;
;; opt-context : extension-context（可选）
;; 扩展上下文；最小示例不使用。
;;
;; 返回值
;; ----
;; string?
;; 加载标记 "guard-loaded"。默认策略不拦截 rm；命令解析失败仍返回 block。

(set! *load-path* (append (list "." "..") *load-path*))

(import (scheme base)
  (liii check)
  (liii list)
  (liii path)
  (liii pi agent tools)
  (liii pi ai message)
  (liii pi ai tools result)
  (liii pi code core extensions)
) ;import

(check-set-mode! 'report-failed)

(define (get-guard-path)
  (path->string
    (path-resolve (if (path-exists? (path "gfcode/guard/index.scm"))
                    (path "gfcode/guard/index.scm")
                    (path "../gfcode/guard/index.scm")
                  ) ;if
    ) ;path-resolve
  ) ;path->string
) ;define

(define (discover-guard-extension)
  (let* ((guard-path (path (get-guard-path)))
         (gfcode-dir (path-parent (path-parent guard-path)))
         (entries (pi-scan-extension-dir gfcode-dir))
        ) ;
    ;; 包内子库（ast/config/policy/...）不得作为独立扩展被发现。
    (check (length entries) => 1)
    (find
      (lambda (entry) (equal? (cdr (assq 'name entry)) '(gfcode guard index)))
      entries
    ) ;find
  ) ;let*
) ;define

(define (emit-guard-event api event payload)
  (pi-emit! api event payload)
) ;define

(define (make-bash-call id command)
  (list (cons 'id id)
    (cons 'name "bash")
    (cons 'arguments (list (cons "command" command)))
  ) ;list
) ;define

;; 1. 通过现有 discovery/loader 发现并加载包入口 (gfcode guard index) 扩展。
;; 断言扫描结果只有 index 一个入口，内部子库不得被单独发现。
(let* ((api (make-extension-api))
       (entry (discover-guard-extension))
       (res (pi-load-extension entry api))
      ) ;
  (check-true (and entry #t))
  (check (cdr (assq 'status res)) => 'ok)
  (check (cdr (assq 'value res)) => "guard-loaded")

  ;; 2. rm 和未命中规则的其他调用均返回 continue。
  (check
    (cdr
      (assq 'action
        (pi-emit! api 'tool_call '((tool . "bash")
                                   (input (command . "rm -rf foo"))))
      ) ;assq
    ) ;cdr
    =>
    'continue
  ) ;check
  (check
    (cdr
      (assq 'action
        (pi-emit! api 'tool_call '((tool . "read") (input (path . "README.md"))))
      ) ;assq
    ) ;cdr
    =>
    'continue
  ) ;check

  ;; 3. 接入真实工具管线：block 后计数执行器不运行，普通命令正常执行。
  (let* ((executed '())
         (config
           (list (cons 'emit-extension-event
                   (lambda (event payload) (emit-guard-event api event payload))
                 ) ;cons
             (cons 'execute-tool-call
               (lambda (name args . options)
                 (set! executed (cons (cons name args) executed))
                 (pi-tool-result "executed" #f)
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;config
         (blocked-msg (pi-execute-one-tool-call (make-bash-call "blocked" "rm foo >") #f 10 config)
         ) ;blocked-msg
         (allowed-msg (pi-execute-one-tool-call (make-bash-call "allowed" "rm -rf foo") #f 10 config)
         ) ;allowed-msg
        ) ;
    (check (pi-tool-result-message-is-error blocked-msg) => #t)
    (check (length executed) => 1)
    (check (pi-tool-result-message-is-error allowed-msg) => #f)
    (check (caar executed) => "bash")
  ) ;let*
) ;let*

(check-report)
