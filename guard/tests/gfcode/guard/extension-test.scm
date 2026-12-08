;; extension
;; 注册 Guard 的 tool_call 监听器，提供最小的执行前拦截示例。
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
;; 加载标记 "guard-loaded"。精确匹配 bash 命令 echo "Hello World" 时，
;; 监听器返回 block；其他工具调用返回 continue。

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
    (path-resolve (if (path-exists? (path "gfcode/guard.scm"))
                    (path "gfcode/guard.scm")
                    (path "../gfcode/guard.scm")
                  ) ;if
    ) ;path-resolve
  ) ;path->string
) ;define

(define (discover-guard-extension)
  (let* ((guard-path (path (get-guard-path)))
         (gfcode-dir (path-parent guard-path))
         (entries (pi-scan-extension-dir gfcode-dir))
        ) ;
    (find
      (lambda (entry) (equal? (cdr (assq 'name entry)) '(gfcode guard)))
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

;; 1. 通过现有 discovery/loader 发现并加载单文件 (gfcode guard) 扩展。
(let* ((api (make-extension-api))
       (entry (discover-guard-extension))
       (res (pi-load-extension entry api))
      ) ;
  (check-true (and entry #t))
  (check (cdr (assq 'status res)) => 'ok)
  (check (cdr (assq 'value res)) => "guard-loaded")

  ;; 2. 仅精确匹配示例命令，其他命令与非 bash 工具不受影响。
  (let ((blocked
          (pi-emit! api
            'tool_call
            '((tool . "bash") (input (command . "echo \"Hello World\"")))
          ) ;pi-emit!
        ) ;blocked
       ) ;
    (check (cdr (assq 'action blocked)) => 'block)
    (check (cdr (assq 'reason blocked))
      =>
      "Guard example: echo \"Hello World\" is blocked"
    ) ;check
  ) ;let
  (check
    (cdr
      (assq 'action
        (pi-emit! api
          'tool_call
          '((tool . "bash") (input (command . "echo \"Hello\"")))
        ) ;pi-emit!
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

  ;; 3. 接入真实工具管线：block 后计数执行器不运行，普通 echo 正常执行。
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
         (blocked-msg (pi-execute-one-tool-call (make-bash-call "blocked" "echo \"Hello World\"")
                        #f
                        10
                        config
                      ) ;pi-execute-one-tool-call
         ) ;blocked-msg
         (allowed-msg (pi-execute-one-tool-call (make-bash-call "allowed" "echo \"Hello\"")
                        #f
                        10
                        config
                      ) ;pi-execute-one-tool-call
         ) ;allowed-msg
        ) ;
    (check (pi-tool-result-message-is-error blocked-msg) => #t)
    (check (pi-extract-tool-result-text blocked-msg)
      =>
      "Guard example: echo \"Hello World\" is blocked"
    ) ;check
    (check (length executed) => 1)
    (check (pi-tool-result-message-is-error allowed-msg) => #f)
    (check (caar executed) => "bash")
  ) ;let*
) ;let*

(check-report)
