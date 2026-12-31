;; sh-guard-check-ast
;; 含活动 glob 模式的命令在 Guard 审批阶段即被拒绝：sh-guard-check-ast
;; 检测到 sh-glob 节点时返回 block 决策，reason 明确提示不支持 globbing，
;; 不得把它当作静态路径审批或降级为未知动态参数。
;;
;; 语法
;; ----
;; (sh-guard-check-ast ast cwd policy)
;;
;; 参数
;; ----
;; ast : pair?
;; sh-stem 语法树。
;; cwd : string?
;; 分析工作目录。
;; policy : sh-guard-policy?
;; 当前策略。
;;
;; 返回值
;; ------
;; sh-guard-decision?
;; 含 sh-glob 时返回 effect 为 block 的决策，violation reason 提示
;; gfsh 不支持 pathname expansion；rule-id 为 block.globbing。

(import (scheme base)
  (liii check)
  (liii gfsh parser)
  (gfcode guard ast)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define policy (make-sh-guard-policy '() #f))

;; 活动 glob 参数被拒绝
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "rm *.log") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'block
) ;check
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "cat a*.txt") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'block
) ;check
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "ls ?") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'block
) ;check
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "cat [abc].scm") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'block
) ;check

(for-each
  (lambda (src)
    (let ((decision (sh-guard-check-ast (bash->sh-stem src) "/ws" policy)))
      (check (sh-guard-decision-effect decision) => 'block)
      (check (map sh-guard-violation-rule-id (sh-guard-decision-violations decision))
        =>
        '("block.globbing")
      ) ;check
    ) ;let
  ) ;lambda
  '("case $x in $(echo *.txt)) echo ok ;; esac" "*.sh arg" "$DIR/*.sh arg")
) ;for-each

;; 拒绝消息明确提示不支持 globbing
(let ((decision (sh-guard-check-ast (bash->sh-stem "rm *.log") "/ws" policy)))
  (check (sh-guard-decision-effect decision) => 'block)
  (let ((v (car (sh-guard-decision-violations decision))))
    (check (sh-guard-violation-effect v) => 'block)
    (check (sh-guard-violation-rule-id v) => "block.globbing")
    (check (sh-guard-violation-reason v)
      =>
      "gfsh: pathname expansion (globbing) is not supported; quote or escape the pattern to pass it literally"
    ) ;check
  ) ;let
) ;let

;; 重定向目标含 glob 被拒绝
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "cat > *.out") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'block
) ;check

;; 命令组合中的 glob 成员被拒绝
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "echo a && rm *.tmp") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'block
) ;check
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "cat *.log | grep x") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'block
) ;check

;; 引号保护的字面通配符（非 sh-glob）不被拒绝
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "echo '*.log'") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'allow
) ;check
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "echo \"*.log\"") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'allow
) ;check

;; 反斜杠转义的通配符（非 sh-glob）不被拒绝
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "echo \\*.log") "/ws" policy)
       ) ;sh-guard-decision-effect
  =>
  'allow
) ;check

(check-report)
