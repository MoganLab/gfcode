;; sh-guard-decide-invocations
;; 对遍历出的命令调用匹配策略，按优先级和 block 覆盖 allow 汇总决策。
;;
;; 语法
;; ----
;; (sh-guard-decide-invocations invocations policy)
;;
;; 参数
;; ----
;; invocations : list?
;; sh-guard-walk 返回的命令调用列表。
;;
;; policy : sh-guard-policy?
;; 已加载的策略记录。
;;
;; 返回值
;; ----
;; sh-guard-decision?
;; 无命中时 allow；命中时最高优先级生效，同优先级 block 覆盖 allow。
;; policy 的配置错误始终 block。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii gfsh parser)
  (liii json)
  (gfcode guard config)
  (gfcode guard policy)
  (gfcode guard types)
  (gfcode guard walker)
) ;import
(check-set-mode! 'report-failed)

(define (policy-from-json text)
  (sh-guard-parse-policy (string->json text))
) ;define

(define (decide text policy)
  (sh-guard-decide-invocations (sh-guard-walk (bash->sh-stem text)) policy)
) ;define

(define (effect decision)
  (sh-guard-decision-effect decision)
) ;define

(define (ids decision)
  (map sh-guard-violation-rule-id (sh-guard-decision-violations decision))
) ;define

(define p
  (policy-from-json "{\"rules\":[{\"id\":\"echo-example\",\"effect\":\"block\",\"command\":\"echo\",\"args\":[\"Hello World\"],\"reason\":\"example blocked\"}]}"
  ) ;policy-from-json
) ;define
(check (effect (decide "echo \"Hello World\"" p)) => 'block)
(check (ids (decide "echo \"Hello World\"" p)) => '("echo-example"))
(check (effect (decide "echo \"Hello\"" p)) => 'allow)
(check (effect (decide "echo ok | cat && echo \"Hello World\"" p)) => 'block)
(check (effect (decide "echo $(echo \"Hello World\")" p)) => 'block)
(check (effect (decide "printf 'echo \"Hello World\"'" p)) => 'allow)
(check (effect (decide "cat <<'EOF'\necho \"Hello World\"\nEOF" p)) => 'allow)

(define canonical
  (policy-from-json "{\"rules\":[{\"id\":\"git-reset\",\"effect\":\"block\",\"command\":\"git\",\"subcommand\":\"reset\",\"requiredOptions\":[\"--hard\"]}]}"
  ) ;policy-from-json
) ;define
(check (effect (decide "git reset --hard" canonical)) => 'block)
(check (effect (decide "git status" canonical)) => 'allow)
(check (effect (decide "git reset --soft" canonical)) => 'allow)
(check (effect (decide "C:\\\\tools\\\\GIT.EXE reset --hard" canonical))
  =>
  'block
) ;check

(define options
  (policy-from-json "{\"rules\":[{\"id\":\"safe-list\",\"effect\":\"allow\",\"command\":\"ls\",\"forbiddenOptions\":[\"--recursive\"]}]}"
  ) ;policy-from-json
) ;define
(check (effect (decide "ls -l" options)) => 'allow)
(check (effect (decide "ls --recursive" options)) => 'allow)
(check (length (sh-guard-decision-violations (decide "ls -l" options))) => 1)
(check (length (sh-guard-decision-violations (decide "ls --recursive" options)))
  =>
  0
) ;check

(define dynamic
  (policy-from-json "{\"rules\":[{\"id\":\"echo-any\",\"effect\":\"block\",\"command\":\"echo\",\"dynamicArgs\":\"block\"}]}"
  ) ;policy-from-json
) ;define
(check (effect (decide "echo $VALUE" dynamic)) => 'block)
(check (effect (decide "echo static" dynamic)) => 'block)
(check (effect (decide "printf $VALUE" dynamic)) => 'allow)

(define priorities
  (policy-from-json "{\"rules\":[{\"id\":\"allow-echo\",\"effect\":\"allow\",\"priority\":10,\"command\":\"echo\"},{\"id\":\"block-echo\",\"effect\":\"block\",\"priority\":20,\"command\":\"echo\"}]}"
  ) ;policy-from-json
) ;define
(check (effect (decide "echo ok" priorities)) => 'block)
(check (length (sh-guard-decision-violations (decide "echo ok" priorities)))
  =>
  2
) ;check
(check (effect (decide "echo \"$VALUE\"" priorities)) => 'block)

(check (sh-guard-canonical-command "/usr/bin/RM.EXE") => "rm")
(check (sh-guard-canonical-command 'git) => "git")

(check-report)
