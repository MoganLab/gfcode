;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard walker)
  (import (scheme base)
    (scheme char)
    (liii error)
    (liii list)
    (liii os)
    (liii path)
    (liii string)
    (gfcode guard types)
    (gfcode guard walk-ctx)
    (gfcode guard command sed)
    (gfcode guard command cp)
    (gfcode guard command mv)
    (gfcode guard command rm)
    (gfcode guard command git)
    (gfcode guard command find)
    (gfcode guard command touch)
  ) ;import
  (export sh-guard-walk)
  (begin

    (define (analysis-error message)
      (error 'sh-guard-analysis-error message)
    ) ;define

    (define (require-node ast)
      (unless
        (and (pair? ast) (or (symbol? (car ast)) (pair? (car ast))))
        (analysis-error "invalid sh-stem node")
      ) ;unless
    ) ;define

    (define (dynamic-word? word)
      (cond ((or (string? word) (symbol? word)) #f)
            ((pair? word)
             (case (car word)
                   ((sh-ref sh-tilde sh-cmd sh-proc-in) #t)
                   ((sh-concat) (any dynamic-word? (cdr word)))
                   (else #t)
             ) ;case
            ) ;
            (else #t)
      ) ;cond
    ) ;define

    ;; 收集词内命令替换/进程替换的嵌套调用（安全分析），不展开值。
    ;; 命令替换与进程替换在子 shell 中执行：cwd/变量变更不外泄，故快照恢复。
    (define (walk-word word ctx)
      (cond ((or (string? word) (symbol? word)) '())
            ((pair? word)
             (case (car word)
                   ((sh-ref sh-tilde) '())
                   ((sh-cmd)
                    (unless (= (length word) 2)
                      (analysis-error "invalid sh-cmd node")
                    ) ;unless
                    (let ((snap (ctx-snapshot ctx)))
                      (let ((r (walk-node (cadr word) ctx)))
                        (ctx-restore! ctx snap)
                        r
                      ) ;let
                    ) ;let
                   ) ;
                   ;; 进程替换 <(...) 内部是完整命令，需递归安全分析；
                   ;; 其展开值是 /dev/fd/NN 这类动态路径，归为动态词。
                   ((sh-proc-in)
                    (unless (= (length word) 2)
                      (analysis-error "invalid sh-proc-in node")
                    ) ;unless
                    (let ((snap (ctx-snapshot ctx)))
                      (let ((r (walk-node (cadr word) ctx)))
                        (ctx-restore! ctx snap)
                        r
                      ) ;let
                    ) ;let
                   ) ;
                   ((sh-concat) (append-map (lambda (w) (walk-word w ctx)) (cdr word)))
                   (else (analysis-error "invalid dynamic word"))
             ) ;case
            ) ;
            (else (analysis-error "invalid command word"))
      ) ;cond
    ) ;define

    (define (static-word word ctx)
      (if (or (string? word) (symbol? word))
        (if (symbol? word) (symbol->string word) word)
        (begin
          (walk-word word ctx)
          #f
        ) ;begin
      ) ;if
    ) ;define

    ;; 单次遍历词节点，同时返回静态值与嵌套命令调用，避免二次递归
    ;; 带来的指数级开销（深嵌命令替换场景）。静态词返回 (string . '())；
    ;; 动态词返回 (#f . nested-calls)。
    (define (word-once word ctx)
      (if (or (string? word) (symbol? word))
        (cons (if (symbol? word) (symbol->string word) word) '())
        (cons #f (walk-word word ctx))
      ) ;if
    ) ;define

    (define (invocation-field inv key)
      (let ((e (assq key inv)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    ;; 替换 write-target 字段（保留其余字段顺序）。
    (define (set-write-target inv target)
      (let loop
        ((rest inv) (acc '()))
        (cond
         ((null? rest) (reverse (cons (cons 'write-target target) acc)))
         ((eq? (car (car rest)) 'write-target)
          (append (reverse acc) (list (cons 'write-target target)) (cdr rest))
         ) ;
         (else (loop (cdr rest) (cons (car rest) acc)))
        ) ;cond
      ) ;let
    ) ;define

    ;; 把一个写目标加到 invocation 的写目标列表前（多重重定向累积）。
    (define (prepend-write-target inv target)
      (set-write-target inv
        (cons target (or (invocation-field inv 'write-target) '()))
      ) ;set-write-target
    ) ;define

    (define (command-basename name)
      (let* ((text name)
             (back (string-index-right text #\\))
             (fwd (string-index-right text #\/))
             (sep (if (and back fwd) (max back fwd) (or back fwd)))
             (base (if sep (substring text (+ sep 1)) text))
             (lower (string-downcase base))
             (dot (string-index-right lower #\.))
            ) ;
        (if
          (and dot
            (> dot 0)
            (member (substring lower (+ dot 1)) '("exe" "cmd" "bat" "com"))
          ) ;and
          (substring lower 0 dot)
          lower
        ) ;if
      ) ;let*
    ) ;define

    (define (command-permissions command args ctx)
      (let ((cmd (command-basename command)))
        (cond ((string=? cmd "sed") (sed-permissions (parse-sed args)))
              ((string=? cmd "cp") (cp-permissions (parse-cp args)))
              ((string=? cmd "mv") (mv-permissions (parse-mv args)))
              ((string=? cmd "rm") (rm-permissions (parse-rm args)))
              ((string=? cmd "git") (git-permissions (parse-git args) (ctx-cwd ctx)))
              ((string=? cmd "find") (find-permissions (parse-find args)))
              ((string=? cmd "touch") (touch-permissions (parse-touch args)))
              (else '())
        ) ;cond
      ) ;let
    ) ;define

    (define (permission-targets perms ctx)
      (append-map
        (lambda (perm)
          (let ((kind (sh-guard-permission-kind perm))
                (path (sh-guard-permission-path perm))
                (entry? (sh-guard-permission-entry? perm))
               ) ;
            (if (eq? kind 'write)
              (cond ((eq? path 'unknown-write-target) (list unknown-write-target))
                    ((and (string? path) entry?)
                     (let ((resolved (resolve-entry-path-string path ctx)))
                       (if (eq? resolved unknown-write-target)
                         (list unknown-write-target)
                         (list (cons 'entry resolved))
                       ) ;if
                     ) ;let
                    ) ;
                    ((string? path) (list (resolve-path-string path ctx)))
                    (else (list unknown-write-target))
              ) ;cond
              '()
            ) ;if
          ) ;let
        ) ;lambda
        perms
      ) ;append-map
    ) ;define

    (define (find-deps ctx args)
      (list (cons 'command-permissions command-permissions)
        (cons 'permission-targets permission-targets)
        (cons 'make-ctx (lambda (c) (ctx-snapshot c)))
        (cons 'ctx ctx)
        (cons 'set-unknown ctx-set-cwd-unknown!)
        (cons 'dynamic-word? (lambda (a) (any dynamic-word? a)))
        (cons 'resolve
          (lambda (s) (let ((p (resolve-entry-path-string s ctx))) (and (string? p) p)))
        ) ;cons
      ) ;list
    ) ;define

    (define (make-invocation head args ctx)
      (let ((command (or (static-word head ctx) (tilde-command-name head))))
        (unless (and command (not (string-starts? command "$")))
          (analysis-error "dynamic command name cannot be analyzed safely")
        ) ;unless
        ;; 每个词只遍历一次，同时收集静态值与嵌套调用，避免二次递归
        ;; 造成的指数级开销（深嵌命令替换场景）。
        (let ((pairs (map (lambda (w) (word-once w ctx)) args)))
          (let ((sargs (map car pairs))
                (nested (apply append (map cdr pairs)))
                (dynamic-args?
                  (any (lambda (p) (not (car p))) pairs)
                ) ;dynamic-args?
               ) ;
            (if (and command (string=? (command-basename command) "find"))
              (append (find-walk sargs args (find-deps ctx args)) nested)
              (let ((perms (if (string? command) (command-permissions command sargs ctx) '())))
                (cons (bash-invocation command
                        sargs
                        dynamic-args?
                        perms
                        (permission-targets perms ctx)
                      ) ;bash-invocation
                  nested
                ) ;cons
              ) ;let
            ) ;if
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    ;; command/builtin 内置包装器运行真正的 shell 内置命令，其 cd 等
    ;; 副作用外泄到当前 shell。command 解析自身选项：
    ;;   -p      使用默认 PATH，跳过（不影响写分析）；
    ;;   -v/-V   报告模式，打印后退出不执行 -> 返回 '()（无调用）；
    ;;   --       结束选项，其后为真正命令；
    ;;   其他 -XXX  不支持的选项 -> 抛 sh-guard-analysis-error。
    ;; builtin 不接食自身选项，第一个词即真正命令。
    ;; 返回以真正命令开头的词表，或 '() 表示终止模式。
    (define (unwrap-command-wrapper wrapper words)
      (if (eq? wrapper 'builtin) words (skip-command-options words))
    ) ;define

    (define (skip-command-options words)
      (cond ((null? words) '())
            ((not (string? (car words))) words)
            ((string=? (car words) "--") (cdr words))
            ((string=? (car words) "-p") (skip-command-options (cdr words)))
            ((or (string=? (car words) "-v") (string=? (car words) "-V")) '())
            ((string-starts? (car words) "-") (analysis-error "unsupported command option"))
            (else words)
      ) ;cond
    ) ;define

    (define (walk-simple ast ctx)
      (let* ((env? (eq? (car ast) 'env))
             (words
               (cond (env? (env-command-args (cdr ast)))
                     ((eq? (car ast) 'command) (unwrap-command-wrapper 'command (cdr ast)))
                     ((eq? (car ast) 'builtin) (unwrap-command-wrapper 'builtin (cdr ast)))
                     (else ast)
               ) ;cond
             ) ;words
            ) ;
        (if (null? words)
          '()
          (let ((invs (make-invocation (car words) (cdr words) ctx)))
            ;; env 在子进程环境执行外部程序，cd 不外泄到父 shell，
            ;; 故不跟踪其 cwd 变更；其余直接命令（含 command/builtin
            ;; 包装的）cd 副作用外泄。
            (when
              (and (not env?)
                (pair? invs)
                (string? (invocation-field (car invs) 'command))
                (string=? (invocation-field (car invs) 'command) "cd")
              ) ;and
              (apply-cd! ctx (cdr words))
            ) ;when
            invs
          ) ;let
        ) ;if
      ) ;let*
    ) ;define

    (define (walk-words words ctx)
      (append-map (lambda (w) (walk-word w ctx)) words)
    ) ;define

    (define (walk-body-nodes nodes ctx)
      (append-map (lambda (n) (walk-node n ctx)) nodes)
    ) ;define

    ;; 从基准快照分析节点（恢复后分析），返回 (invs . after-snap)，
    ;; 用于当前 shell 控制流分支保守合并终态。分析后 ctx 仍留在 after-snap，
    ;; 调用方负责后续恢复或合并。
    (define (walk-from-snap node base-snap ctx)
      (ctx-restore! ctx base-snap)
      (let ((invs (walk-node node ctx)))
        (cons invs (ctx-snapshot ctx))
      ) ;let
    ) ;define

    ;; 循环体定点分析：体可能迭代 0 次或多次，每次从上一轮终态分析，收集
    ;; 各可达状态下的写目标；当终态收敛（与某已分析态等价）时停止，返回已
    ;; 收集的写目标。若达到迭代上限仍未收敛，则将 ctx 的 cwd/变量标为未知
    ;; （fail-closed），并追加一条 unknown-write-target 调用，避免后续未分析
    ;; 迭代中的写目标被静默丢弃而放行。body-fn 从给定状态恢复 ctx 后分析体，
    ;; 返回 (invs . after-snap)。返回所有轮次的 invs 附加列表。
    (define loop-iteration-bound 3)
    (define (walk-loop-fixpoint body-fn initial-state ctx)
      (let loop
        ((cur initial-state) (seen (list initial-state)) (invs '()) (n 0))
        (cond
         ((>= n loop-iteration-bound)
          (ctx-set-cwd-unknown! ctx)
          (ctx-mark-all-vars-unknown! ctx)
          (append (apply append (reverse invs))
            (list (bash-invocation #f '() #f '() (list unknown-write-target)))
          ) ;append
         ) ;
         (else
           (let ((result (body-fn cur ctx)))
             (let ((after (cdr result)))
               (if (any (lambda (s) (snapshot-equal? s after)) seen)
                 (begin
                   (ctx-restore! ctx after)
                   (apply append (reverse (cons (car result) invs)))
                 ) ;begin
                 (loop after (cons after seen) (cons (car result) invs) (+ n 1))
               ) ;if
             ) ;let
           ) ;let
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; sh-and/sh-or 操作数顺序执行但 B 是否运行依赖 A 的成败，静态无法
    ;; 判定。A 从入口顺序分析；B 从 A 的终态分析（其写目标按 A 后的 cwd/变量
    ;; 解析），与 sh-seq 同。终态则保守合并：B 运行后状态或 A 后状态（B 被跳过），
    ;; 两者不一致时 cwd/变量标记未知，使后续相对写目标 fail-closed。
    (define (walk-and-or nodes ctx)
      (let loop
        ((rest nodes) (after-A-snap (ctx-snapshot ctx)) (invs '()) (snaps '()))
        (cond ((null? rest) (ctx-join-snapshots! ctx snaps) (apply append (reverse invs)))
              (else (ctx-restore! ctx after-A-snap)
                (let ((r (walk-node (car rest) ctx)))
                  (let ((after-B-snap (ctx-snapshot ctx)))
                    (loop (cdr rest)
                      after-B-snap
                      (cons r invs)
                      (cons after-A-snap (cons after-B-snap snaps))
                    ) ;loop
                  ) ;let
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (walk-redirect op nodes ctx)
      (unless (= (length nodes) 2)
        (analysis-error "invalid redirect sh-stem node")
      ) ;unless
      (let ((target (car nodes)) (inner (cadr nodes)))
        ;; 目标内的命令替换需递归安全分析；'stdout 无嵌套命令。heredoc
        ;; 输入重定向的写目标本身为 #f（非写操作），但其未加引号的 payload
        ;; 含命令替换（shell 会执行），需递归安全分析；加引号的 payload 是
        ;; 纯字符串（walk-word 对字符串返回 '()）。
        (let ((target-calls
                (cond ((redirect-target-stdout? target) '())
                      ((and (pair? target) (eq? (car target) 'sh-heredoc))
                       (walk-word (cadr target) ctx)
                      ) ;
                      (else (walk-word target ctx))
                ) ;cond
              ) ;target-calls
              (write-target (redirect-write-target op target ctx))
             ) ;
          (let ((inner-invs (walk-node inner ctx)))
            (let ((attached
                    (if write-target
                      (map (lambda (inv) (prepend-write-target inv write-target)) inner-invs)
                      inner-invs
                    ) ;if
                  ) ;attached
                 ) ;
              (append target-calls
                (if (and write-target (null? inner-invs))
                  (list (bash-invocation #f '() #f '() (list write-target)))
                  attached
                ) ;if
              ) ;append
            ) ;let
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    ;; 在给定状态上绑定循环变量为某项后分析体，返回 (invs . after-snap)。
    (define (walk-for-body-once body var item-val base-snap ctx)
      (ctx-restore! ctx base-snap)
      (ctx-put-var! ctx var item-val)
      (let ((invs (walk-node body ctx)))
        (cons invs (ctx-snapshot ctx))
      ) ;let
    ) ;define

    (define (walk-for nodes ctx)
      (unless (and (= (length nodes) 3) (string? (car nodes)))
        (analysis-error "invalid sh-for node")
      ) ;unless
      (let ((words (cadr nodes)) (var (car nodes)) (body (caddr nodes)))
        (unless (and (pair? words) (eq? (car words) 'sh-list))
          (analysis-error "invalid sh-for word list")
        ) ;unless
        ;; for 体在当前 shell 执行，列表中每一项顺序迭代一次：shell 在第一次
        ;; 迭代前展开整个词表，故所有列表项均在 base（词表求值后、任何体运行前）
        ;; 快照展开并保存；体从上一项迭代后的状态分析（捕获累积 cd/变量），绑定
        ;; 保存的项值（动态项为 #f，确保不回退 getenv）。空列表迭代 0 次。
        (let ((word-invs (walk-words (cdr words) ctx)))
          (let ((base (ctx-snapshot ctx)))
            (ctx-restore! ctx base)
            (let ((item-vals (map (lambda (w) (expand-word-to-string w ctx)) (cdr words))))
              (if (null? item-vals)
                (begin
                  (ctx-restore! ctx base)
                  word-invs
                ) ;begin
                (let loop
                  ((rest item-vals) (cur base) (invs (list word-invs)))
                  (if (null? rest)
                    (begin
                      (ctx-restore! ctx cur)
                      (apply append (reverse invs))
                    ) ;begin
                    (let ((result (walk-for-body-once body var (car rest) cur ctx)))
                      (loop (cdr rest) (cdr result) (cons (car result) invs))
                    ) ;let
                  ) ;if
                ) ;let
              ) ;if
            ) ;let
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    ;; (sh-case word ((sh-list pat ...) body) ...)：逐分支检查模式中的
    ;; 动态词（如 $(...) 命令替换）与分支体命令；执行层不支持 case
    ;; 是 gfsh 的职责，guard 仍需静态分析其中的命令。case 仅一个分支执行，
    ;; 各分支从入口态独立分析，终态保守合并，不一致则 cwd/变量未知。
    (define (walk-case nodes ctx)
      (when (null? nodes)
        (analysis-error "invalid sh-case node")
      ) ;when
      (let ((entry (ctx-snapshot ctx)))
        (let ((word-invs (walk-word (car nodes) ctx)))
          (let ((base (ctx-snapshot ctx)))
            (let loop
              ((clauses (cdr nodes)) (invs-acc (list word-invs)) (snaps (list base)))
              (cond ((null? clauses)
                     (ctx-join-snapshots! ctx snaps)
                     (apply append (reverse invs-acc))
                    ) ;
                    (else
                      (let ((result (walk-case-clause-from-snap (car clauses) base ctx)))
                        (loop (cdr clauses) (cons (car result) invs-acc) (cons (cdr result) snaps))
                      ) ;let
                    ) ;else
              ) ;cond
            ) ;let
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (walk-case-clause-from-snap clause base-snap ctx)
      (unless (and (pair? clause)
                (= (length clause) 2)
                (pair? (car clause))
                (eq? (caar clause) 'sh-list)
              ) ;and
        (analysis-error "invalid sh-case clause")
      ) ;unless
      (ctx-restore! ctx base-snap)
      (let ((invs (append (walk-words (cdar clause) ctx) (walk-node (cadr clause) ctx))))
        (cons invs (ctx-snapshot ctx))
      ) ;let
    ) ;define

    (define (walk-set nodes ctx)
      (unless (and (= (length nodes) 2) (string? (car nodes)))
        (analysis-error "invalid sh-set node")
      ) ;unless
      (let ((calls (walk-word (cadr nodes) ctx)))
        (let ((v (expand-word-to-string (cadr nodes) ctx)))
          (ctx-put-var! ctx (car nodes) v)
        ) ;let
        calls
      ) ;let
    ) ;define

    (define (walk-node ast ctx)
      (require-node ast)
      ;; 命令头是展开节点（(sh-concat (sh-tilde) ...) 等）：case 的
      ;; datum 匹配对 list key 会按成员语义误入 sh-tilde 等 word 分支，
      ;; 先按 pair 分流交给 walk-simple 做命令名分析。
      (if (pair? (car ast)) (walk-simple ast ctx) (walk-node-symbol ast ctx))
    ) ;define

    (define (walk-node-symbol ast ctx)
      (case (car ast)
            ((noop) '())
            ((sh-and sh-or) (walk-and-or (cdr ast) ctx))
            ((sh-seq sh-group) (walk-body-nodes (cdr ast) ctx))
            ((sh-pipe)
             (let ((snap (ctx-snapshot ctx)))
               (let ((r
                       (append-map
                         (lambda (n) (let ((r (walk-node n ctx))) (ctx-restore! ctx snap) r))
                         (cdr ast)
                       ) ;append-map
                     ) ;r
                    ) ;
                 (ctx-restore! ctx snap)
                 r
               ) ;let
             ) ;let
            ) ;
            ((sh-not)
             (unless (= (length (cdr ast)) 1)
               (analysis-error "invalid unary sh-stem node")
             ) ;unless
             ;; ! 只取反退出状态，内层命令在当前 shell 执行，cd/变量副作用
             ;; 外泄，故保留分析后的 ctx（与 sh-seq 同）。内层的 if/while 等
             ;; 条件流已由其分支合并保守处理。
             (walk-node (car (cdr ast)) ctx)
            ) ;
            ((sh-bg)
             (unless (= (length (cdr ast)) 1)
               (analysis-error "invalid unary sh-stem node")
             ) ;unless
             ;; & 后台子 shell 执行，cwd/变量不外泄到父 shell，恢复入口态。
             (let ((snap (ctx-snapshot ctx)))
               (let ((r (walk-node (car (cdr ast)) ctx)))
                 (ctx-restore! ctx snap)
                 r
               ) ;let
             ) ;let
            ) ;
            ((sh-if)
             (unless (= (length (cdr ast)) 3)
               (analysis-error "invalid sh-if node")
             ) ;unless
             (let ((parts (cdr ast)))
               ;; cond 在当前 shell 执行，副作用外泄；then/else 仅其一执行，
               ;; 均从 cond 后态分析，终态保守合并，不一致则 cwd/变量未知。
               (let ((cond-invs (walk-node (car parts) ctx)))
                 (let ((base (ctx-snapshot ctx)))
                   (let ((then-result (walk-from-snap (cadr parts) base ctx)))
                     (let ((else-result (walk-from-snap (caddr parts) base ctx)))
                       (ctx-join-snapshots! ctx (list (cdr then-result) (cdr else-result)))
                       (append cond-invs (car then-result) (car else-result))
                     ) ;let
                   ) ;let
                 ) ;let
               ) ;let
             ) ;let
            ) ;
            ((sh-while)
             (unless (= (length (cdr ast)) 2)
               (analysis-error "invalid sh-while node")
             ) ;unless
             (let ((parts (cdr ast)))
               ;; while 体可能迭代 0 次或多次，终态不确定。cond 在当前 shell
               ;; 执行副作用外泄；体从 cond 后态定点分析（每轮从上一轮终态分析，
               ;; 收集各可达状态下的写目标），未收敛则终态 cwd/变量未知（fail-closed），
               ;; 0 次迭代则终态为 cond 后态。
               (let ((cond-invs (walk-node (car parts) ctx)))
                 (let ((base (ctx-snapshot ctx)))
                   (let ((body-fn
                           (lambda (state ctx)
                             (ctx-restore! ctx state)
                             (cons (walk-node (cadr parts) ctx) (ctx-snapshot ctx))
                           ) ;lambda
                         ) ;body-fn
                        ) ;
                     ;; 循环退出状态 = 合并(体后收敛状态, cond 后基准状态)：
                     ;; 体可能迭代 0 次（条件不成立），故不能仅取体后状态。
                     ;; 两者不一致时合并为未知（cwd/变量 fail-closed）。
                     (let ((body-invs (walk-loop-fixpoint body-fn base ctx)))
                       (ctx-join-snapshots! ctx (list (ctx-snapshot ctx) base))
                       (append cond-invs body-invs)
                     ) ;let
                   ) ;let
                 ) ;let
               ) ;let
             ) ;let
            ) ;
            ((sh-case) (walk-case (cdr ast) ctx))
            ((sh-out sh-append sh-err sh-in) (walk-redirect (car ast) (cdr ast) ctx))
            ((sh-for) (walk-for (cdr ast) ctx))
            ((sh-set) (walk-set (cdr ast) ctx))
            ((gfsh)
             (let ((snap (ctx-snapshot ctx)))
               (let ((r (walk-body-nodes (cdr ast) ctx)))
                 (ctx-restore! ctx snap)
                 r
               ) ;let
             ) ;let
            ) ;
            ((sh-cmd sh-ref sh-tilde sh-concat sh-list sh-heredoc)
             (analysis-error "word node used as a command")
            ) ;
            ((break continue)
             ;; 循环控制改变实际退出点，静态分析尚不支持 break/continue；
             ;; 抛分析错误使策略 fail-closed，而非当普通命令继续分析。
             (analysis-error "break/continue not supported in guard analysis")
            ) ;
            (else (walk-simple ast ctx))
      ) ;case
    ) ;define

    ;; 把单个 invocation 的写目标列表展平为多条 invocation（每个写目标一条），
    ;; 无写目标的命令保留一条 write-target=#f。每个写目标独立参与路径裁决。
    (define (expand-write-targets invs)
      (append-map
        (lambda (inv)
          (let ((targets (invocation-field inv 'write-target)))
            (cond
             ((or (not (pair? targets)) (null? targets)) (list (set-write-target inv #f)))
             (else (map (lambda (t) (set-write-target inv t)) targets))
            ) ;cond
          ) ;let
        ) ;lambda
        invs
      ) ;append-map
    ) ;define

    (define* (sh-guard-walk ast (cwd "."))
      (let ((ctx (make-ctx cwd)))
        (expand-write-targets (walk-node ast ctx))
      ) ;let
    ) ;define*

  ) ;begin
) ;define-library
