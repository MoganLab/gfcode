;; sh-guard-decide-invocations
;; 对遍历出的命令调用匹配策略，按优先级和 block 覆盖 allow 汇总决策。
;;
;; 语法
;; ----
;; (sh-guard-decide-invocations invocations policy [cwd])
;;
;; 参数
;; ----
;; invocations : list?
;; sh-guard-walk 返回的命令调用列表，或 adapter 合成的 edit/write 调用。
;;
;; policy : sh-guard-policy?
;; 已加载的策略记录。
;;
;; opt-cwd : string?
;; 可选的工作目录，用于解析 pathPrefix 与写目标路径；缺省为 "."。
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
  (liii os)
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

;; tool 维度：edit / write 规则不匹配 bash 调用，反之亦然。

(define (file-invocation tool raw-path)
  (list (cons 'tool tool)
    (cons 'command tool)
    (cons 'args (list raw-path))
    (cons 'dynamic-command? #f)
    (cons 'dynamic-args? #f)
    (cons 'write-target raw-path)
  ) ;list
) ;define

(define (decide-file tool raw-path policy)
  (sh-guard-decide-invocations (list (file-invocation tool raw-path))
    policy
    (getcwd)
  ) ;sh-guard-decide-invocations
) ;define

(define outside-workspace
  (policy-from-json "{\"rules\":[{\"id\":\"block.edit.outside\",\"effect\":\"block\",\"priority\":20,\"tool\":\"edit\",\"pathPrefix\":\".\",\"pathPrefixNegate\":true,\"reason\":\"outside workspace\"}]}"
  ) ;policy-from-json
) ;define
(check (effect (decide-file "edit" "notes.txt" outside-workspace)) => 'allow)
(check (effect (decide-file "edit" "sub/notes.txt" outside-workspace))
  =>
  'allow
) ;check
(check (effect (decide-file "edit" "../outside.txt" outside-workspace))
  =>
  'block
) ;check
(check (ids (decide-file "edit" "../outside.txt" outside-workspace))
  =>
  '("block.edit.outside")
) ;check
(check (effect (decide-file "write" "../outside.txt" outside-workspace))
  =>
  'allow
) ;check
(check (effect (decide "echo hi" outside-workspace)) => 'allow)

;; 限定路径但不取反：只拦工作区内。

(define inside-workspace
  (policy-from-json "{\"rules\":[{\"id\":\"block.write.inside\",\"effect\":\"block\",\"tool\":\"write\",\"pathPrefix\":\".\",\"reason\":\"inside workspace\"}]}"
  ) ;policy-from-json
) ;define
(check (effect (decide-file "write" "notes.txt" inside-workspace)) => 'block)
(check (effect (decide-file "write" "../outside.txt" inside-workspace))
  =>
  'allow
) ;check

;; 规则限定路径但 invocation 没有写目标时不命中。
(check
  (effect
    (sh-guard-decide-invocations (list (list (cons 'tool "write")
                                         (cons 'command "write")
                                         (cons 'args '())
                                         (cons 'dynamic-command? #f)
                                         (cons 'dynamic-args? #f)
                                       ) ;list
                                 ) ;list
      inside-workspace
      (getcwd)
    ) ;sh-guard-decide-invocations
  ) ;effect
  =>
  'allow
) ;check

;; command 缺省或取 '*' 表示任意命令。

(define any-bash
  (policy-from-json "{\"rules\":[{\"id\":\"block.any\",\"effect\":\"block\",\"command\":\"*\",\"reason\":\"any\"}]}"
  ) ;policy-from-json
) ;define
(check (effect (decide "echo hi" any-bash)) => 'block)
(check (effect (decide "git status" any-bash)) => 'block)

(define no-command
  (policy-from-json "{\"rules\":[{\"id\":\"block.all\",\"effect\":\"block\",\"reason\":\"all\"}]}"
  ) ;policy-from-json
) ;define
(check (effect (decide "echo hi" no-command)) => 'block)
(check (effect (decide-file "edit" "../outside.txt" no-command)) => 'allow)

(check-report)
