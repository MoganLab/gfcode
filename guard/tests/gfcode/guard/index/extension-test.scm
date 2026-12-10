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
;; 临时叠加层开启期间，叠加规则（如工作区内禁止 edit / write）在默认
;; policy 之上生效，窗口结束后恢复。

(import (scheme base)
  (liii check)
  (liii list)
  (liii path)
  (liii pi agent tools)
  (liii pi ai message)
  (liii pi ai tools result)
  (liii pi code core extensions)
  (liii pi code core tools)
  (gfcode guard overlay)
  (gfcode guard readonly)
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

  ;; 2b. 临时叠加层：窗口内工作区 edit / write 被拦截，系统临时目录仍可写，
  ;; 窗口结束后恢复。
  (check
    (cdr
      (assq 'action
        (pi-emit! api 'tool_call '((tool . "write")
                                   (input (path . "notes.txt"))))
      ) ;assq
    ) ;cdr
    =>
    'continue
  ) ;check
  (sh-guard-with-rule-ids '("block.edit.inside-workspace"
                            "block.write.inside-workspace")
    (lambda ()
      (check
        (cdr
          (assq 'action
            (pi-emit! api 'tool_call '((tool . "edit")
                                       (input (path . "notes.txt"))))
          ) ;assq
        ) ;cdr
        =>
        'block
      ) ;check
      (check
        (cdr
          (assq 'reason
            (pi-emit! api 'tool_call '((tool . "write")
                                       (input (path . "sub/new.txt"))))
          ) ;assq
        ) ;cdr
        =>
        "禁止向当前工作区内的文件写入"
      ) ;check
      (check
        (cdr
          (assq 'action
            (pi-emit! api
              'tool_call
              (list (cons 'tool "write")
                (cons 'input
                  (list
                    (cons 'path
                      (path->string (path-join (path-temp-dir) "gf-guard-review-copy.txt"))
                    ) ;cons
                  ) ;list
                ) ;cons
              ) ;list
            ) ;pi-emit!
          ) ;assq
        ) ;cdr
        =>
        'continue
      ) ;check
    ) ;lambda
  ) ;sh-guard-with-rule-ids
  (check
    (cdr
      (assq 'action
        (pi-emit! api 'tool_call '((tool . "edit") (input (path . "notes.txt"))))
      ) ;assq
    ) ;cdr
    =>
    'continue
  ) ;check

  ;; 2c. 真实 write 工具管线回归：审查临时副本必须实际写入，工作区目标则
  ;; 在执行器之前被拦截；退出窗口后工作区 write 恢复可用。
  (let* ((config
           (list (cons 'emit-extension-event
                   (lambda (event payload) (emit-guard-event api event payload))
                 ) ;cons
             (cons 'execute-tool-call execute-tool-call)
           ) ;list
         ) ;config
         (temp-path (path->string (path-join (path-temp-dir) "gf-guard-review-write-pipeline.txt"))
         ) ;temp-path
         (temp-call
           (list (cons 'id "review-temp")
             (cons 'name "write")
             (cons 'arguments (list (cons "path" temp-path) (cons "content" "verified")))
           ) ;list
         ) ;temp-call
         (workspace-call
           (list (cons 'id "review-workspace")
             (cons 'name "write")
             (cons 'arguments
               (list (cons "path" "gf-guard-review-forbidden.txt") (cons "content" "blocked"))
             ) ;cons
           ) ;list
         ) ;workspace-call
        ) ;
    (when (path-exists? temp-path)
      (delete-file temp-path)
    ) ;when
    (sh-guard-with-rule-ids '("block.write.inside-workspace")
      (lambda ()
        (check-false (pi-tool-result-message-is-error (pi-execute-one-tool-call temp-call #f 10 config)
                     ) ;pi-tool-result-message-is-error
        ) ;check-false
        (check (path-read-text temp-path) => "verified")
        (check-true (pi-tool-result-message-is-error (pi-execute-one-tool-call workspace-call #f 10 config)
                    ) ;pi-tool-result-message-is-error
        ) ;check-true
        (check-false (path-exists? "gf-guard-review-forbidden.txt"))
      ) ;lambda
    ) ;sh-guard-with-rule-ids
    (check-false (pi-tool-result-message-is-error (pi-execute-one-tool-call temp-call #f 10 config)
                 ) ;pi-tool-result-message-is-error
    ) ;check-false
    (check-false (pi-tool-result-message-is-error (pi-execute-one-tool-call workspace-call #f 10 config)
                 ) ;pi-tool-result-message-is-error
    ) ;check-false
    (check (path-read-text "gf-guard-review-forbidden.txt") => "blocked")
    (delete-file temp-path)
    (delete-file "gf-guard-review-forbidden.txt")
  ) ;let*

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

  ;; 4. --read-only 模式：置位后 bash 写意图命令被拦截，只读命令放行。
  ;; edit / write 工具不受只读模式管辖，仍按策略走。放在末尾：只读开关
  ;; 一旦置位不可重置，本测试进程后续不再依赖默认放行语义。
  (sh-guard-read-only!)
  (check
    (cdr
      (assq 'action
        (pi-emit! api 'tool_call '((tool . "bash") (input (command . "rm foo"))))
      ) ;assq
    ) ;cdr
    =>
    'block
  ) ;check
  (check
    (cdr
      (assq 'action
        (pi-emit! api 'tool_call '((tool . "bash")
                                   (input (command . "git status"))))
      ) ;assq
    ) ;cdr
    =>
    'continue
  ) ;check
) ;let*

(check-report)
