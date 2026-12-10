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

(import (scheme base)
  (liii check)
  (liii gfsh parser)
  (liii json)
  (liii list)
  (liii os)
  (liii path)
  (liii shutil)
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

;; 符号链接：按物理落点判定；落点不可判定（悬空链接）时 fail-closed。

(define guarded
  (policy-from-json "{\"rules\":[{\"id\":\"block.write.outside\",\"effect\":\"block\",\"priority\":10,\"tool\":\"write\",\"pathPrefix\":\".\",\"pathPrefixNegate\":true,\"reason\":\"outside blocked\"},{\"id\":\"allow.write.inside\",\"effect\":\"allow\",\"priority\":20,\"tool\":\"write\",\"pathPrefix\":\".\",\"reason\":\"inside allowed\"}]}"
  ) ;policy-from-json
) ;define

(unless (os-windows?)
  (let* ((root (path->string (path-join (path-temp-dir) "gf-guard-symlink")))
         (workspace (path->string (path-join root "workspace")))
         (copy (path->string (path-join root "copy")))
         (outside (path->string (path-join root "outside")))
        ) ;
    (when (path-exists? (path root))
      (rmtree root #t)
    ) ;when
    (path-mkdir workspace :parents #t :exist-ok #t)
    (path-mkdir copy :parents #t :exist-ok #t)
    (path-mkdir outside :parents #t :exist-ok #t)
    (os-call (string-append "ln -s " workspace " " (path->string (path-join copy "ws-link")))
    ) ;os-call
    (os-call (string-append "ln -s "
               (path->string (path-join workspace "missing.txt"))
               " "
               (path->string (path-join copy "dangling"))
             ) ;string-append
    ) ;os-call
    (os-call (string-append "ln -s "
               outside
               " "
               (path->string (path-join copy "outside-link"))
             ) ;string-append
    ) ;os-call
    (let ((decide-in
            (lambda (tool raw-path policy)
              (sh-guard-decide-invocations (list (file-invocation tool raw-path))
                policy
                workspace
              ) ;sh-guard-decide-invocations
            ) ;lambda
          ) ;decide-in
         ) ;
      ;; 经目录链接绕回工作区：物理落点在工作区内，命中“只拦工作区内”。
      (check
        (effect (decide-in "write"
                  (path->string (path-join copy "ws-link" "new.txt"))
                  inside-workspace
                ) ;decide-in
        ) ;effect
        =>
        'block
      ) ;check
      ;; 链接指向工作区外：物理落点在工作区外，放行。
      (check
        (effect (decide-in "write"
                  (path->string (path-join copy "outside-link" "new.txt"))
                  inside-workspace
                ) ;decide-in
        ) ;effect
        =>
        'allow
      ) ;check
      ;; 悬空链接：落点不可判定，block 规则命中、allow 规则不命中。
      (check
        (effect (decide-in "write" (path->string (path-join copy "dangling")) guarded))
        =>
        'block
      ) ;check
      ;; 可判定的普通路径仍按优先级：工作区内 allow 覆盖工作区外 block。
      (check
        (effect (decide-in "write" (path->string (path-join workspace "new.txt")) guarded)
        ) ;effect
        =>
        'allow
      ) ;check
    ) ;let
    (rmtree root #t)
  ) ;let*
) ;unless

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

;; @tmpdir 特殊 token：规则侧 pathPrefix 以整段 "@tmpdir" 开头时展开为平台临时
;; 目录（TMPDIR > TEMP > TMP，缺省 /tmp）。写目标本身不展开。

(define saved-tmpdir (getenv "TMPDIR"))

(define saved-temp (getenv "TEMP"))

(define saved-tmp (getenv "TMP"))

(define probe-root
  (string-append
    (path->string (path-parent (path (getcwd))))
    "/gf-guard-tmpdir-probe"
  ) ;string-append
) ;define

(define tmpdir-policy
  (policy-from-json "{\"rules\":[{\"id\":\"block.write.outside\",\"effect\":\"block\",\"priority\":20,\"tool\":\"write\",\"pathPrefix\":\".\",\"pathPrefixNegate\":true,\"reason\":\"outside workspace\"},{\"id\":\"allow.write.tmpdir\",\"effect\":\"allow\",\"priority\":30,\"tool\":\"write\",\"pathPrefix\":\"@tmpdir\",\"reason\":\"tmpdir allowed\"}]}"
  ) ;policy-from-json
) ;define

(define tmpdir-sub-policy
  (policy-from-json "{\"rules\":[{\"id\":\"allow.write.tmpdir-sub\",\"effect\":\"allow\",\"priority\":30,\"tool\":\"write\",\"pathPrefix\":\"@tmpdir/sub\",\"reason\":\"tmpdir sub allowed\"}]}"
  ) ;policy-from-json
) ;define

(define tmpdirx-policy
  (policy-from-json "{\"rules\":[{\"id\":\"block.write.tmpdirx\",\"effect\":\"block\",\"tool\":\"write\",\"pathPrefix\":\"@tmpdirx\",\"reason\":\"not a token\"}]}"
  ) ;policy-from-json
) ;define

(check-true (putenv "TMPDIR" probe-root))
(check-true (putenv "TEMP" (string-append (getcwd) "/gf-guard-temp-probe")))
(check-true (putenv "TMP" (string-append (getcwd) "/gf-guard-tmp-probe")))

;; TMPDIR 优先：临时目录内 allow(30) 压过工作区外 block(20)，命中记录都保留。
(check (effect (decide-file "write" (string-append probe-root "/notes.txt") tmpdir-policy)
       ) ;effect
  =>
  'allow
) ;check
(check (ids (decide-file "write" (string-append probe-root "/notes.txt") tmpdir-policy)
       ) ;ids
  =>
  '("block.write.outside" "allow.write.tmpdir")
) ;check
;; token 独占路径段，临时目录根本身也命中。
(check (ids (decide-file "write" probe-root tmpdir-policy))
  =>
  '("block.write.outside" "allow.write.tmpdir")
) ;check
;; 规则侧可带子路径：@tmpdir/sub 只覆盖临时目录下的 sub。
(check (ids (decide-file "write"
              (string-append probe-root "/sub/notes.txt")
              tmpdir-sub-policy
            ) ;decide-file
       ) ;ids
  =>
  '("allow.write.tmpdir-sub")
) ;check
(check (ids (decide-file "write"
              (string-append probe-root "/other/notes.txt")
              tmpdir-sub-policy
            ) ;decide-file
       ) ;ids
  =>
  '()
) ;check
;; ".." 逃逸临时目录后不命中 allow，仍被工作区外规则拦截。
(check (effect (decide-file "write"
                 (string-append probe-root "/../gf-guard-outside-probe.txt")
                 tmpdir-policy
               ) ;decide-file
       ) ;effect
  =>
  'block
) ;check
(check (ids (decide-file "write"
              (string-append probe-root "/../gf-guard-outside-probe.txt")
              tmpdir-policy
            ) ;decide-file
       ) ;ids
  =>
  '("block.write.outside")
) ;check
;; @tmpdirx 不是 token：按普通相对路径解析，不指向临时目录。
(check (ids (decide-file "write" (string-append probe-root "/notes.txt") tmpdirx-policy)
       ) ;ids
  =>
  '()
) ;check
(check (ids (decide-file "write" "@tmpdirx/notes.txt" tmpdirx-policy))
  =>
  '("block.write.tmpdirx")
) ;check
;; 写目标里的 @tmpdir 不展开：目标仍是工作区内的普通相对路径。
(check (ids (decide-file "write" "@tmpdir/notes.txt" tmpdir-policy)) => '())

;; TMPDIR 为空时依次回退 TEMP、TMP，再回退 /tmp。
(check-true (putenv "TMPDIR" ""))
(check
  (ids (decide-file "write"
         (string-append (getcwd) "/gf-guard-temp-probe/notes.txt")
         tmpdir-policy
       ) ;decide-file
  ) ;ids
  =>
  '("allow.write.tmpdir")
) ;check
(check-true (putenv "TEMP" ""))
(check
  (ids (decide-file "write"
         (string-append (getcwd) "/gf-guard-tmp-probe/notes.txt")
         tmpdir-policy
       ) ;decide-file
  ) ;ids
  =>
  '("allow.write.tmpdir")
) ;check
(check-true (putenv "TMP" ""))
(check-true
  (and
    (member "allow.write.tmpdir"
      (ids
        (decide-file "write"
          (path->string (path-resolve (path "/tmp/gf-guard-probe.txt")))
          tmpdir-policy
        ) ;decide-file
      ) ;ids
    ) ;member
    #t
  ) ;and
) ;check-true

(define (restore-env name value)
  (putenv name (if (string? value) value ""))
) ;define
(restore-env "TMPDIR" saved-tmpdir)
(restore-env "TEMP" saved-temp)
(restore-env "TMP" saved-tmp)

(check-report)
