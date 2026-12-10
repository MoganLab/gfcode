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
;; 加载标记 "guard-loaded"。内置默认 policy 的 default 集合经 rule-id
;; 引用 resources/rules/block.bash.rm.json，命中 bash rm 命令时返回 block；
;; 其他工具调用返回 continue。临时叠加层开启期间，叠加规则（如工作区内
;; 禁止 edit / write）在默认 policy 之上生效，窗口结束后恢复。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../.."
            "guard" "../guard"
          ) ;list
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii list)
  (liii path)
  (liii pi agent tools)
  (liii pi ai message)
  (liii pi ai tools result)
  (liii pi code core extensions)
  (gfcode guard overlay)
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

  ;; 2. 命中默认 policy 的 block.bash.rm 规则时 block；其他命令与非 bash 工具 continue。
  (let ((blocked
          (pi-emit! api 'tool_call '((tool . "bash")
                                     (input (command . "rm -rf foo"))))
        ) ;blocked
       ) ;
    (check (cdr (assq 'action blocked)) => 'block)
    (check (cdr (assq 'reason blocked))
      =>
      "禁止执行 rm 命令，请改用 trash 命令移到回收站"
    ) ;check
  ) ;let
  (check
    (cdr
      (assq 'action
        (pi-emit! api 'tool_call '((tool . "bash")
                                   (input (command . "echo hi"))))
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

  ;; 2b. 临时叠加层：窗口内工作区 edit / write 被拦截，窗口外与窗口结束后恢复。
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
            (pi-emit! api 'tool_call '((tool . "write")
                                       (input (path . "../outside.txt"))))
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
         (blocked-msg (pi-execute-one-tool-call (make-bash-call "blocked" "rm -rf foo") #f 10 config)
         ) ;blocked-msg
         (allowed-msg (pi-execute-one-tool-call (make-bash-call "allowed" "echo hi") #f 10 config)
         ) ;allowed-msg
        ) ;
    (check (pi-tool-result-message-is-error blocked-msg) => #t)
    (check (pi-extract-tool-result-text blocked-msg)
      =>
      "禁止执行 rm 命令，请改用 trash 命令移到回收站"
    ) ;check
    (check (length executed) => 1)
    (check (pi-tool-result-message-is-error allowed-msg) => #f)
    (check (caar executed) => "bash")
  ) ;let*
) ;let*

(check-report)
