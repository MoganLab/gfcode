;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 只读模式（--read-only）：进程级开关，置位后 bash 工具里对文件或目录的
;; 改动操作一律拦截。edit / write 工具本就受策略管辖，叠加层（或后续策略）
;; 负责其只读约束；本模块只管 bash 命令的副作用分析。
;;
;; 开关设计仿照 (liii pi code core extensions discovery) 的 --no-guard：
;; 只用进程内 flag + argv，绝不写环境变量（putenv 会被子进程继承，agent
;; 启动的 gf pi 会跟着变成 read-only）。TUI 的 agent 跑在 go 起的独立 s7
;; 会话，主会话的进程内 flag 对 worker 不可见；但 worker 与主会话同进程、
;; 共享 argv，故再从 (command-line) 兜底识别 --read-only，保证 worker
;; 会话同样生效。

(define-library (gfcode guard readonly)
  (import (scheme base) (scheme process-context) (liii string))
  (export sh-guard-read-only! sh-guard-read-only? sh-guard-read-only-decision
    ast-writes?
  ) ;export
  (begin

    (define *read-only* #f)

    (define (%read-only-cli-arg?)
      (let ((argv (command-line)))
        (and (list? argv) (and (member "--read-only" argv) #t))
      ) ;let
    ) ;define

    (define (sh-guard-read-only!)
      (set! *read-only* #t)
    ) ;define

    (define (sh-guard-read-only?)
      (or *read-only* (%read-only-cli-arg?))
    ) ;define

    ;; 恒为改动的命令：不带重定向也会修改文件系统，只读模式下直接拦截。
    ;; 多功能命令（git/npm 等）不在此列，按 %read-only-subcommands 放行
    ;; 只读子命令、其余子命令一律拦截。
    ;; 清单按用途分组、字母序排列，便于审阅与扩展；重定向检测会补上漏网
    ;; 命令的写操作，追求覆盖面而非绝对完备。
    (define %mutating-commands
      '(;; 文件系统对象增删改
        "chmod"
        "chown"
        "cp"
        "ln"
        "mkdir"
        "mkfifo"
        "mknod"
        "mktemp"
        "mv"
        "rm"
        "rmdir"
        "touch"
        "truncate"
        ;; 内容写入/追加/覆盖
        "dd"
        "install"
        "tee"
        ;; 下载落盘
        "curl"
        "wget"
        ;; 编辑器/文本改写
        "sed"
        "vim"
        "vi"
        "nano"
        "ed"
        ;; 打包/解包（会创建/覆写归档或解包输出目录）
        "tar"
        "zip"
        "unzip"
        "gzip"
        "gunzip"
        "bzip2"
        "xz"
        ;; 磁盘/分区
        "fdisk"
        "mkfs"
        "mount"
        "umount"
        ;; 进程/系统副作用
        "kill"
        "pkill"
        "shutdown"
        "reboot"
        ;; 构建系统（默认产出产物文件）
        "make"
        "cmake")
    ) ;define

    (define (%mutating-command? name)
      (and (string? name) (and (member name %mutating-commands) #t))
    ) ;define

    ;; 多功能命令的只读子命令清单：其余子命令一律拦截。未知/动态子命令
    ;; 同样拦截（只读模式 fail-closed），避免 `git <动态>` 绕过检测。
    (define %read-only-subcommands
      '(("git" "status" "log" "show" "diff" "blame" "ls-files" "ls-tree"
         "branch" "remote" "rev-parse" "cat-file" "config" "grep" "shortlog"
         "reflog" "describe" "name-rev" "whatchanged")
        ("npm" "ls" "list" "outdated" "view" "info" "explain" "why" "version"
         "root" "config" "ping" "repo")
        ("pnpm" "ls" "list" "outdated" "why" "view" "info" "config" "root"
         "version")
        ("yarn" "info" "list" "outdated" "why" "version" "config")
        ("cargo" "tree" "metadata" "search" "locate-project" "vendor" "init")
        ("pip" "list" "show" "search" "index" "hash" "debug" "cache")
        ("go" "doc" "version" "env" "list" "vet" "fmt" "help"))
    ) ;define

    ;; 静态命令名：纯字符串/符号词。env 节点首词可能是 K=V 赋值，跳过赋值
    ;; 词才取命令名。动态词（sh-ref/sh-concat/sh-cmd/sh-tilde/sh-proc-in）
    ;; 不是命令名，返回 #f，交由调用方按命令体递归。
    (define (assignment-word? word)
      (and (string? word) (let ((idx (string-index word #\=))) (and idx (> idx 0))))
    ) ;define

    ;; 命令判定：恒变命令直接 #t；多功能命令看子命令是否在只读清单中
    ;; （未给子命令或子命令动态亦拦，fail-closed）；其余命令靠重定向检测。
    (define (%read-only-subcommands-for name)
      (let ((entry (assoc name %read-only-subcommands)))
        (and entry (cdr entry))
      ) ;let
    ) ;define

    (define (%command-mutates? name args)
      (cond ((not (string? name)) #f)
            ((%mutating-command? name) #t)
            ((%read-only-subcommands-for name)
             (not (%subcommand-in-readonly-list? args (%read-only-subcommands-for name)))
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    ;; 多功能命令的子命令：第一个不以 - 开头的静态词。动态词或无子命令
    ;; 一律视为非只读（拦），与只读模式 fail-closed 一致。
    (define (%subcommand-in-readonly-list? args readonly-list)
      (let loop
        ((rest args))
        (cond ((null? rest) #f)
              ((not (string? (car rest)))
               ;; 动态词位置：若内嵌写意图另行检查，但作为子命令视为非只读
               (or (and (dynamic-word? (car rest)) (walk-dynamic-word (car rest))) #f)
              ) ;
              ((string-starts? (car rest) "-") (loop (cdr rest)))
              ((member (car rest) readonly-list) #t)
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    ;; 静态命令名：纯字符串/符号词。env 节点首词可能是 K=V 赋值，跳过赋值
    ;; 词才取命令名。动态词不是命令名，返回 #f，交由调用方按命令体递归。
    (define (static-command-name word)
      (cond ((string? word) (if (assignment-word? word) #f word))
            ((symbol? word) (symbol->string word))
            (else #f)
      ) ;cond
    ) ;define

    ;; 动态词：含变量/命令替换/波浪号，递归分析其内部命令（如 `echo $(rm x)`
    ;; 内嵌的 rm）。sh-heredoc 是数据，不作命令处理。
    (define (dynamic-word? word)
      (and (pair? word)
        (memq (car word) '(sh-ref sh-tilde sh-cmd sh-proc-in sh-concat))
      ) ;and
    ) ;define

    (define (walk-dynamic-word word)
      (cond ((not (pair? word)) #f)
            ((memq (car word) '(sh-ref sh-tilde sh-proc-in)) #f)
            ((eq? (car word) 'sh-cmd) (ast-writes? (cadr word)))
            ((eq? (car word) 'sh-concat) (words-write? (cdr word)))
            (else #f)
      ) ;cond
    ) ;define

    ;; env 节点：(env "K=V" cmd args ...)，跳过 K=V 赋值词后取第一个非赋值词
    ;; 作为命令名；其后的词作为该命令的参数处理。赋值词不算写意图。
    (define (env-command-name args)
      (let loop
        ((rest args))
        (cond ((null? rest) #f)
              ((assignment-word? (car rest)) (loop (cdr rest)))
              (else (static-command-name (car rest)))
        ) ;cond
      ) ;let
    ) ;define

    ;; env 节点真实命令的参数：跳过 K=V 赋值词与命令名之后的剩余词。
    (define (env-command-args args)
      (let loop
        ((rest args) (seen-command? #f))
        (cond ((null? rest) '())
              ((not seen-command?)
               (if (assignment-word? (car rest))
                 (loop (cdr rest) #f)
                 ;; 第一个非赋值词是命令名，其后的词才是命令参数
                 (cdr rest)
               ) ;if
              ) ;
              (else rest)
        ) ;cond
      ) ;let
    ) ;define

    ;; env 节点参数中赋值词之后的静态命令名及全部词，用于判定写意图。
    (define (env-args-write? args)
      (let loop
        ((rest args) (past-assigns? #f))
        (cond ((null? rest) #f)
              ((not past-assigns?)
               (if (assignment-word? (car rest)) (loop (cdr rest) #f) (loop (cdr rest) #t))
              ) ;
              (else
                (or (and (dynamic-word? (car rest)) (walk-dynamic-word (car rest)))
                  (loop (cdr rest) #t)
                ) ;or
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 遍历普通命令参数中的动态词，看是否内嵌写意图。静态字符串词不算。
    (define (args-write? args)
      (let loop
        ((rest args))
        (cond ((null? rest) #f)
              ((dynamic-word? (car rest))
               (or (walk-dynamic-word (car rest)) (loop (cdr rest)))
              ) ;
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (words-write? words)
      (let loop
        ((rest words))
        (cond ((null? rest) #f)
              ((writes? (car rest)) #t)
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    ;; 重定向写文件：sh-out / sh-append / sh-err 指向真实文件即写意图。
    ;; sh-err 目标为 'stdout（2>&1）把标准错误并入标准输出，不落盘，不算
    ;; 写。sh-in（<）是读输入，不影响只读约束。sh-heredoc 是数据而非路径。
    (define (redirect-writes-file? target)
      (cond ((string? target) #t)
            ((and (pair? target) (eq? (car target) 'quote)) #f)
            (else #f)
      ) ;cond
    ) ;define

    ;; writes?：AST 节点是否含写意图（#t）或可证安全（#f）。
    ;; 写意图来源：写文件的重定向，或 %mutating-commands 中的命令，或内嵌
    ;; 在动态词里的写意图。非法节点不算写意图——只读模式只拦截明确的写操作，
    ;; 结构非法交给既有 guard 的 analysis-error block 兜底，职责不重叠。
    (define (writes? ast)
      (cond ((not (pair? ast)) #f)
            ((eq? (car ast) 'noop) #f)
            ((memq (car ast) '(sh-set)) #f)
            ((memq (car ast) '(sh-and sh-or sh-seq sh-pipe gfsh sh-group))
             (words-write? (cdr ast))
            ) ;
            ((memq (car ast) '(sh-not sh-bg)) (writes-one? (cdr ast)))
            ((memq (car ast) '(sh-if sh-while sh-for)) (words-write? (cdr ast)))
            ((memq (car ast) '(sh-out sh-append sh-err))
             (or (redirect-writes-file? (cadr ast)) (writes-one? (cddr ast)))
            ) ;
            ((eq? (car ast) 'sh-in) (writes-one? (cdr ast)))
            ((eq? (car ast) 'env)
             ;; env 包装命令：跳过 K=V 赋值词后判定真实命令名与其参数。
             (let* ((args (cdr ast))
                    (cmd-name (env-command-name args))
                    (cmd-args (env-command-args args))
                   ) ;
               (or (and cmd-name (%command-mutates? cmd-name cmd-args)) (env-args-write? args))
             ) ;let*
            ) ;
            (else
              ;; 普通命令：(cmd-name arg ...)。
              (let ((cmd-name (static-command-name (car ast))))
                (or (and cmd-name (%command-mutates? cmd-name (cdr ast)))
                  (args-write? (cdr ast))
                ) ;or
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (writes-one? nodes)
      (and (pair? nodes) (writes? (car nodes)))
    ) ;define

    ;; ast-writes? 为对外入口，沿用 writes? 语义。
    (define (ast-writes? ast)
      (writes? ast)
    ) ;define

    (define (sh-guard-read-only-decision ast)
      (if (and (sh-guard-read-only?) (ast-writes? ast)) 'block 'continue)
    ) ;define

  ) ;begin
) ;define-library
