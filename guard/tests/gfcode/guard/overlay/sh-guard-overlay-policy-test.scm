;; sh-guard-overlay-policy
;; 把当前临时叠加层合并进 base policy，得到本次工具调用实际使用的策略。
;;
;; 语法
;; ----
;; (sh-guard-overlay-policy base)
;;
;; 参数
;; ----
;; base : sh-guard-policy?
;; 已加载的策略快照（通常是内置、用户、项目三层合并结果）。
;;
;; 返回值
;; ----
;; sh-guard-policy?
;; 没有叠加层或 base 已带配置错误时原样返回 base；否则返回按 id 合并叠加规则后的
;; policy（同 id 规则覆盖 base）。叠加规则加载失败时返回带 config-error 的 policy，
;; 后续决策一律 block。

(import (scheme base)
  (liii check)
  (liii json)
  (liii os)
  (liii path)
  (gfcode guard config)
  (gfcode guard overlay)
  (gfcode guard policy)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define (policy-from text)
  (sh-guard-parse-policy (string->json text))
) ;define

(define (ids policy)
  (map sh-guard-rule-id (sh-guard-policy-rules policy))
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

(define (effect tool raw-path policy)
  (sh-guard-decision-effect (sh-guard-decide-invocations (list (file-invocation tool raw-path))
                              policy
                              (getcwd)
                            ) ;sh-guard-decide-invocations
  ) ;sh-guard-decision-effect
) ;define

(define base
  (policy-from "{\"rules\":[{\"id\":\"base\",\"effect\":\"block\",\"command\":\"rm\"}]}"
  ) ;policy-from
) ;define

;; 没有叠加层时原样返回。
(check (ids (sh-guard-overlay-policy base)) => '("base"))

;; 叠加两条只读规则：追加到 base，并拦截工作区内的 edit / write。
(sh-guard-with-rule-ids '("block.edit.inside-workspace"
                          "block.write.inside-workspace")
  (lambda ()
    (let ((policy (sh-guard-overlay-policy base)))
      (check-false (sh-guard-policy-config-error policy))
      (check (ids policy)
        =>
        '("base" "block.edit.inside-workspace" "block.write.inside-workspace")
      ) ;check
      (check (effect "edit" "notes.txt" policy) => 'block)
      (check (effect "write" "sub/notes.txt" policy) => 'block)
      (check (effect "edit" "../outside.txt" policy) => 'allow)
      (check (effect "write" "../outside.txt" policy) => 'allow)
    ) ;let
  ) ;lambda
) ;sh-guard-with-rule-ids

;; 回归：默认策略叠加“只拦工作区内”后，普通工作区外路径仍应 block；
;; 只有高优先级 @tmpdir allow 能放行审查临时副本，不能再让 write 全面失效。
(sh-guard-with-rule-ids '("block.write.inside-workspace")
  (lambda ()
    (let ((policy (sh-guard-overlay-policy (sh-guard-load-policy (getcwd)))))
      (check (effect "write" "notes.txt" policy) => 'block)
      (check (effect "write" "../outside.txt" policy) => 'block)
      (check
        (effect "write"
          (path->string (path-join (path-temp-dir) "gf-guard-review-copy.txt"))
          policy
        ) ;effect
        =>
        'allow
      ) ;check
    ) ;let
  ) ;lambda
) ;sh-guard-with-rule-ids

;; 同 id 规则由叠加层覆盖 base。
(let ((shadowed (policy-from "{\"rules\":[{\"id\":\"block.write.inside-workspace\",\"effect\":\"allow\",\"tool\":\"write\"}]}"
                ) ;policy-from
      ) ;shadowed
     ) ;
  (sh-guard-with-rule-ids '("block.write.inside-workspace")
    (lambda ()
      (check (effect "write" "notes.txt" (sh-guard-overlay-policy shadowed))
        =>
        'block
      ) ;check
    ) ;lambda
  ) ;sh-guard-with-rule-ids
) ;let

;; base 已带配置错误时原样返回。
(check (sh-guard-policy-config-error (sh-guard-overlay-policy (make-sh-guard-policy '() "broken"))
       ) ;sh-guard-policy-config-error
  =>
  "broken"
) ;check

;; 叠加规则加载失败：fail-closed，配置错误优先于所有普通规则。
(sh-guard-with-rule-ids '("no.such.rule")
  (lambda ()
    (let ((policy (sh-guard-overlay-policy base)))
      (check-true (string? (sh-guard-policy-config-error policy)))
      (check (sh-guard-decision-effect (sh-guard-decide-invocations '() policy))
        =>
        'block
      ) ;check
    ) ;let
  ) ;lambda
) ;sh-guard-with-rule-ids

(check-report)
