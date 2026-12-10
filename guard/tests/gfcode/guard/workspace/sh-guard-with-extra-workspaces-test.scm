;; sh-guard-decide-invocations / sh-guard-with-extra-workspaces
;; 额外工作区（add-dir）：outside-workspace（pathPrefixNegate）规则把主 cwd 与
;; 所有 extra workspace 目录都视为"工作区内"，目标在任一目录内即放行，都不在才阻断。
;; @workspace 记号在 pathPrefix 中等价于 "."（主 cwd）。
;;
;; 语法
;; ----
;; (sh-guard-decide-invocations invocations policy [cwd])
;; (sh-guard-with-extra-workspaces dirs thunk)
;;
;; 参数
;; ----
;; invocations : list?
;; edit/write 合成调用列表。
;;
;; policy : sh-guard-policy?
;; 已加载的策略记录。
;;
;; cwd : string?
;; 主工作目录。
;;
;; dirs : list
;; 额外工作区目录（绝对路径字符串）列表，在 thunk 期间绑定到 guard 动态参数。
;;
;; thunk : procedure?
;; 无参过程，期间内 guard 判定并入 extra workspace。
;;
;; 返回值
;; ----
;; sh-guard-decision?
;; 目标在主 cwd 或任一 extra 目录内 allow；都不在 block。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii shutil)
  (gfcode guard config)
  (gfcode guard policy)
  (gfcode guard workspace)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define (policy-from-json text)
  (sh-guard-parse-policy (string->json text))
) ;define

(define (effect decision)
  (sh-guard-decision-effect decision)
) ;define

(define (file-invocation tool raw-path)
  (list (cons 'tool tool)
    (cons 'command tool)
    (cons 'args (list raw-path))
    (cons 'dynamic-command? #f)
    (cons 'dynamic-args? #f)
    (cons 'write-target raw-path)
  ) ;list
) ;define

(define (decide-file tool raw-path policy cwd)
  (sh-guard-decide-invocations (list (file-invocation tool raw-path)) policy cwd)
) ;define

(define outside-workspace
  (policy-from-json "{\"rules\":[{\"id\":\"block.write.outside\",\"effect\":\"block\",\"priority\":20,\"tool\":\"write\",\"pathPrefix\":\".\",\"pathPrefixNegate\":true,\"reason\":\"outside workspace\"}]}"
  ) ;policy-from-json
) ;define

(define at-workspace
  (policy-from-json "{\"rules\":[{\"id\":\"block.write.outside\",\"effect\":\"block\",\"priority\":20,\"tool\":\"write\",\"pathPrefix\":\"@workspace\",\"pathPrefixNegate\":true,\"reason\":\"outside workspace\"}]}"
  ) ;policy-from-json
) ;define

;; 真实目录：主工作区 + 一个额外工作区，另有一个不属于任何工作区的目录。
(let* ((root (path->string (path-join (path-temp-dir) "gf-guard-extra-ws")))
       (workspace (path->string (path-join root "workspace")))
       (extra (path->string (path-join root "extra")))
       (outside (path->string (path-join root "outside")))
      ) ;
  (when (path-exists? (path root))
    (rmtree root #t)
  ) ;when
  (path-mkdir workspace :parents #t :exist-ok #t)
  (path-mkdir extra :parents #t :exist-ok #t)
  (path-mkdir outside :parents #t :exist-ok #t)

  ;; 无 extra：主 cwd 内放行，extra / outside 目录内阻断。
  (check (effect (decide-file "write"
                   (path->string (path-join workspace "a.txt"))
                   outside-workspace
                   workspace
                 ) ;decide-file
         ) ;effect
    =>
    'allow
  ) ;check
  (check (effect (decide-file "write"
                   (path->string (path-join extra "b.txt"))
                   outside-workspace
                   workspace
                 ) ;decide-file
         ) ;effect
    =>
    'block
  ) ;check

  ;; 绑定 extra：extra 目录内的写目标也算工作区内，放行。
  (check
    (effect
      (sh-guard-with-extra-workspaces (list extra)
        (lambda ()
          (decide-file "write"
            (path->string (path-join extra "b.txt"))
            outside-workspace
            workspace
          ) ;decide-file
        ) ;lambda
      ) ;sh-guard-with-extra-workspaces
    ) ;effect
    =>
    'allow
  ) ;check

  ;; 主 cwd 内仍放行。
  (check
    (effect
      (sh-guard-with-extra-workspaces (list extra)
        (lambda ()
          (decide-file "write"
            (path->string (path-join workspace "a.txt"))
            outside-workspace
            workspace
          ) ;decide-file
        ) ;lambda
      ) ;sh-guard-with-extra-workspaces
    ) ;effect
    =>
    'allow
  ) ;check

  ;; 不在任何工作区内仍阻断。
  (check
    (effect
      (sh-guard-with-extra-workspaces (list extra)
        (lambda ()
          (decide-file "write"
            (path->string (path-join outside "c.txt"))
            outside-workspace
            workspace
          ) ;decide-file
        ) ;lambda
      ) ;sh-guard-with-extra-workspaces
    ) ;effect
    =>
    'block
  ) ;check

  ;; @workspace 记号与 "." 等价：无 extra 时主 cwd 内放行、extra 内阻断。
  (check (effect (decide-file "write"
                   (path->string (path-join workspace "a.txt"))
                   at-workspace
                   workspace
                 ) ;decide-file
         ) ;effect
    =>
    'allow
  ) ;check
  (check (effect (decide-file "write"
                   (path->string (path-join extra "b.txt"))
                   at-workspace
                   workspace
                 ) ;decide-file
         ) ;effect
    =>
    'block
  ) ;check

  ;; 作用域结束后 extra 绑定恢复，extra 目录重新视为工作区外。
  (check (effect (decide-file "write"
                   (path->string (path-join extra "b.txt"))
                   outside-workspace
                   workspace
                 ) ;decide-file
         ) ;effect
    =>
    'block
  ) ;check

  (rmtree root #t)
) ;let*

(check-report)
