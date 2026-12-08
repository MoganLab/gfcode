;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the Apache License, Version 2.0 (the "License");
;; you may not use this file except in compliance with the License.
;; You may obtain a copy of the License at
;;
;; http://www.apache.org/licenses/LICENSE-2.0
;;
;; Unless required by applicable law or agreed to in writing, software
;; distributed under the License is distributed on an "AS IS" BASIS,
;; WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
;; See the License for the specific language governing permissions and limitations
;; under the License.
;;

(define-library (liii gfsh eval)
  (import (scheme base)
    (scheme write)
    (scheme file)
    (scheme read)
    (liii os)
    (liii path)
    (liii string)
    (liii subprocess)
    (liii subprocess run)
    (srfi srfi-1)
    (liii gfsh builtin)
    (liii gfsh state)
    (liii gfsh resolve)
    (liii gfsh lookup)
    (liii gfsh type)
    (liii gfsh command)
    (liii gfsh scoop)
    (liii gfsh exit)
    (liii gfsh opts)
    (liii gfsh expand)
    (liii gfsh redirect-scope)
    (liii gfsh redirect)
  ) ;import
  (export sh-stem-eval sh-stem-eval-file sh-stem-read-all)
  (begin

    (define (eval-seq stmts opts)
      (let loop
        ((cur stmts) (last-code 0))
        (if (null? cur)
          last-code
          (loop (cdr cur) (sh-stem-eval-with-opts (car cur) opts))
        ) ;if
      ) ;let
    ) ;define

    (define (eval-and stmts opts)
      (let loop
        ((cur stmts))
        (cond ((null? cur) 0)
              ((null? (cdr cur)) (sh-stem-eval-with-opts (car cur) opts))
              (else
                (let ((code (sh-stem-eval-with-opts (car cur) opts)))
                  (if (= code 0) (loop (cdr cur)) code)
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (eval-or stmts opts)
      (let loop
        ((cur stmts))
        (cond ((null? cur) 0)
              ((null? (cdr cur)) (sh-stem-eval-with-opts (car cur) opts))
              (else
                (let ((code (sh-stem-eval-with-opts (car cur) opts)))
                  (if (= code 0) 0 (loop (cdr cur)))
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (eval-for-loop var raw-items body opts)
      (let loop
        ((cur (expand-arg-list raw-items sh-stem-eval)) (last-code 0))
        (if (null? cur)
          last-code
          (begin
            (sh-var-set! var (car cur))
            (loop (cdr cur) (sh-stem-eval-with-opts body opts))
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

    ;; 展开管道成员：返回 (管道级 . 该级重定向opts)。管道级为命令 list
    ;; （简单命令，由 eval-pipe-stage 交给 %run-values）或 stem 节点
    ;; （sh-group 分组，由 eval-pipe-stage 在本进程求值）。
    ;; run-pipe 不支持 per-stage 重定向，故在这里把成员自带的重定向
    ;; 折算成该级 opts。剥完重定向后仍是其他组合子（sh-and/sh-pipe/gfsh
    ;; 子 shell 等）无法映射为单级子进程，明确报可读 value-error，
    ;; 而非在展开阶段抛难读的 unknown arg expansion node。
    (define (pipe-member->stage c)
      (let ((cmd (unwrap-redirects c)) (redir-opts (pipe-member-redirect-opts c (lambda (cmd) (eval-cmd-for-output cmd sh-stem-eval)))))
        (cond
         ((symbol? cmd)
          ;; 手写 stem 里的裸符号 command 等价于 (command)：按内建整节点交给
          ;; gf sh 子进程，避免被当成外部命令派生而误报 command not found。
          (if (eq? cmd 'command)
            (cons
              (list "gf" "sh" (with-output-to-string (lambda () (write (list cmd)))))
              redir-opts
            ) ;cons
            (cons (list (sh-resolve-command-head (symbol->string cmd))) redir-opts)
          ) ;if
         ) ;
         ;; { A; B; } 分组：bash 里管道成员在子 shell 中执行，故整组
         ;; 序列化后交给 gf sh 子进程（同 sh-bg 的组合子处理），分组内
         ;; cd/变量变更不外泄，整组 stdout 作为该级输出喂下游。
         ((and (pair? cmd) (eq? (car cmd) 'sh-group))
          (cons
            (list "gf" "sh" (with-output-to-string (lambda () (write cmd))))
            redir-opts
          ) ;cons
         ) ;
         ;; command 内建：查询模式（-v/-V）与执行模式都无法映射为单级子进程，
         ;; 整节点序列化后交给 gf sh 子进程求值（与 sh-group 同构；执行模式
         ;; 在子 shell 中运行，同样对齐 bash 管道成员语义）。
         ((and (pair? cmd) (eq? (car cmd) 'command))
          (cons
            (list "gf" "sh" (with-output-to-string (lambda () (write cmd))))
            redir-opts
          ) ;cons
         ) ;
         ((and (pair? cmd) (symbol? (car cmd)) (not (sh-special-form? (car cmd))))
          (cons
            (cons (sh-resolve-command-head (symbol->string (car cmd)))
              (expand-arg-list (cdr cmd) sh-stem-eval)
            ) ;cons
            redir-opts
          ) ;cons
         ) ;
         (else (error 'value-error "gfsh: 管道成员不支持组合子包裹" cmd))
        ) ;cond
      ) ;let
    ) ;define

    ;; 管道单级执行：默认 stdout 捕获为字符串喂下一级、stderr 按 bash 语义
    ;; 实时直通终端（tee）；成员自带重定向（stage-opts）优先于这些缺省：
    ;; - :stdout 指向文件/discard 时该级不进管道，下游收到空输入；
    ;; - :stderr 显式指定（含 2>&1 的 'stdout）时不再 tee；
    ;; - :stdin / :input（< 文件、heredoc）优先于上游管道输入。
    ;; 返回 (喂给下游的文本 . 退出码)；退出码交由 eval-pipe 累计首个失败码。
    (define (eval-pipe-stage stage input timeout outer-opts)
      (let* ((cmd-list (car stage))
             ;; 优先级：成员自带重定向 > 管道外层重定向 > 内存管道缺省。
             (stage-opts (merge-opts (cdr stage) outer-opts))
             (stdin-set? (or (opts-has? stage-opts :stdin) (opts-has? stage-opts :input)))
             (stdout-set? (opts-has? stage-opts :stdout))
             (defaults (append (if stdin-set? '() (list :input input))
                         (list :timeout timeout :stdout 'capture :stderr 'tee)
                       ) ;append
             ) ;defaults
             ;; 逐级派生同样受分组作用域约束：外层分组已写过该目标时改追加。
             (run-opts (scope-stream-opts (merge-opts stage-opts defaults)))
            ) ;
        (let-values (((out err code) (apply %run-values (cons cmd-list run-opts))))
          (cons (if stdout-set? "" out) code)
        ) ;let-values
      ) ;let*
    ) ;define

    ;; 管道逐级串联（内存管道，与 run-pipe 语义一致）：每级 stdout
    ;; 捕获为字符串作为下一级 :input。成员自带重定向（> >> 2> 2>&1 < <<）
    ;; 由 pipe-member->stage 折算成该级 opts——run-pipe 不支持 per-stage
    ;; 重定向，故 eval-pipe 自行逐级串联实现。
    ;; 管道外层重定向（(sh-err f (sh-pipe ...)) 等）按 bash 作用于整条管道：
    ;; 先剥到真正的 sh-pipe 节点，:stderr/:stdin/:input 下发给每一级，
    ;; :stdout 只作用于末级输出（中途级 stdout 必须继续喂下游）。
    ;; 末端 stdout 按 opts :stdout 写文件/丢弃/回显；
    ;; 中途命令失败时不短路：其 stdout 仍喂下游（head 等可照常截断显示），
    ;; stderr 已实时直通，退出码取首个失败码（pipefail 语义），全成功为 0。

    ;; 管道外层重定向节点（(sh-err f (sh-pipe ...))）折算为管道级 opts：
    ;; stderr/stdin 类选项由 eval-pipe 下发给每一级，stdout 类选项只作用于
    ;; 末级输出。外层包裹必须先剥掉，否则会被当成末级成员的重定向，
    ;; 使中途级的 stderr/stdin 丢失。
    (define (eval-pipe-outer-opts stem opts)
      (if (redirect-node? stem)
        (eval-pipe-outer-opts (caddr stem)
          (append (redirect-opts (car stem) (cadr stem) (lambda (cmd) (eval-cmd-for-output cmd sh-stem-eval))) opts)
        ) ;eval-pipe-outer-opts
        opts
      ) ;if
    ) ;define

    (define (eval-pipe cmds opts)
      (let* ((timeout (or (opts-ref opts :timeout) (default-timeout)))
             (out (opts-ref opts :stdout))
             ;; 外层 stderr/stdin 缺省：每级都适用，成员自带的同名选项优先。
             ;; :stdout 不入此表，它只决定末级输出的去向。
             (outer-opts (filter-opts opts '(:stderr :stderr-mode :stdin :input)))
             (stages (map pipe-member->stage cmds))
            ) ;
        (let loop
          ((rem stages) (input #f) (last-text #f) (fail-code #f) (written '()))
          (if (null? rem)
            ;; 末端 stdout（last-text）按 opts :stdout 写文件/丢弃/回显；
            ;; 中途有命令失败也照常输出（bash 语义：失败命令的 stdout
            ;; 仍流向下游，head 等下游能照常截断显示）。
            (begin
              (cond
               ((string? out)
                ;; 外层重定向已在作用域入口截断过目标，末尾输出统一追加。
                (if (or (eq? (opts-ref opts :stdout-mode) 'append) (redirect-target-written? out))
                  (path-append-text out last-text)
                  (path-write-text out last-text)
                ) ;if
                (note-redirect-target! out)
               ) ;
               ((eq? out 'discard) #f)
               (else (display last-text))
              ) ;cond
              (or fail-code 0)
            ) ;begin
            (let* ((stage (car rem))
                   ;; 已写过的目标文件改追加，模拟 bash 共享 fd 的不截断语义。
                   (targets (opts-file-targets (append (cdr stage) outer-opts)))
                   (stage-outer
                     (if (any (lambda (f) (member f written)) targets)
                       (opts-force-append outer-opts)
                       outer-opts
                     ) ;if
                   ) ;stage-outer
                   (res (eval-pipe-stage stage input timeout stage-outer))
                   (code (cdr res))
                   (next-fail
                     (or fail-code (and (not (zero? code)) code))
                   ) ;next-fail
                  ) ;
              ;; 不短路：失败级 stdout 仍喂给下游，使 head 等下游可见；
              ;; 记下首个失败退出码，跑完所有级后返回（pipefail 语义）。
              (loop (cdr rem) (car res) (car res) next-fail (append targets written))
            ) ;let*
          ) ;if
        ) ;let
      ) ;let*
    ) ;define

    ;; 后台进程表：每次派生前回收已结束进程并 close 释放句柄，
    ;; 避免僵尸进程累积（spec 4.4 宿主统一管理生命周期）。
    (define *bg-processes* '())

    (define (reap-bg-processes!)
      (set! *bg-processes*
        (filter
          (lambda (p) (if (process-poll p) (begin (process-close p) #f) #t))
          *bg-processes*
        ) ;filter
      ) ;set!
    ) ;define

    ;; sh-bg：简单命令直接异步派生；组合子（spec 4.4 的 A && B &）
    ;; 序列化为 stem 交给 gf sh 子进程整体后台执行，不再展开阶段崩溃。
    (define (eval-bg cmd opts)
      (reap-bg-processes!)
      (let ((full-cmd
              (cond
               ((and (pair? cmd) (symbol? (car cmd)) (not (sh-special-form? (car cmd))))
                (cons (sh-resolve-command-head (symbol->string (car cmd)))
                  (expand-arg-list (cdr cmd) sh-stem-eval)
                ) ;cons
               ) ;
               ((and (pair? cmd) (sh-special-form? (car cmd)))
                (list "gf" "sh" (with-output-to-string (lambda () (write cmd))))
               ) ;
               (else (error 'value-error "gfsh: sh-bg 操作数必须是命令节点" cmd))
              ) ;cond
            ) ;full-cmd
           ) ;
        (set! *bg-processes* (cons (process-spawn full-cmd) *bg-processes*))
        0
      ) ;let
    ) ;define

    ;; 子 shell 在本进程求值，cwd 变化不得外泄：用 dynamic-wind
    ;; 保证中途抛错（如安全拦截、非法节点）时也能恢复原 cwd。
    ;; 注：变量隔离需派生子进程（spec 4.7），属待实现的架构改造。
    (define (eval-subshell cmds opts)
      (let ((orig-cwd (getcwd)))
        (dynamic-wind (lambda () #f)
          ;; 子 shell 边界：捕获 exit 隔离，不外泄到外层 shell
          ;; （bash 语义：( exit 42 ) 不影响外部）。cwd 由 dynamic-wind
          ;; after 恢复，异常跳出时同样执行。
          (lambda () (call-with-exit-boundary (lambda () (eval-seq cmds opts))))
          (lambda () (chdir orig-cwd))
        ) ;dynamic-wind
      ) ;let
    ) ;define

    ;; 整组在内存端口收集输出，结束时一次写盘。内建与外部命令共享
    ;; 当前端口，避免 Windows 上文件端口与子进程各自偏移造成输出覆盖。
    (define (eval-compound-with-output-port cmd opts)
      (let* ((out (opts-ref opts :stdout))
             ;; 当前作用域已写过该目标时改追加，避免抹掉同组前一条命令的输出。
             (mode (if (redirect-target-written? out) 'append (opts-ref opts :stdout-mode)))
             (port #f)
             (original #f)
            ) ;
        (dynamic-wind (lambda ()
                        (set! port (open-output-string))
                        (set! original (current-output-port))
                        (set! (current-output-port) port)
                      ) ;lambda
          (lambda ()
            (parameterize ((current-builtin-output-port port))
              (let ((code (sh-stem-eval-with-opts cmd opts)) (text (get-output-string port)))
                (if (eq? mode 'append) (path-append-text out text) (path-write-text out text))
                (note-redirect-target! out)
                code
              ) ;let
            ) ;parameterize
          ) ;lambda
          (lambda () (set! (current-output-port) original) (close-output-port port))
        ) ;dynamic-wind
      ) ;let*
    ) ;define

    (define (redirect-compound? cmd op new-opts)
      (and (pair? cmd)
        (memq (car cmd) '(sh-seq sh-group sh-and sh-or sh-not sh-if gfsh sh-for))
        (memq op '(sh-out sh-append))
        (string? (opts-ref new-opts :stdout))
      ) ;and
    ) ;define

    (define (eval-redirect op args opts)
      (let* ((cmd (cadr args))
             (own-opts (redirect-opts op (car args) (lambda (cmd) (eval-cmd-for-output cmd sh-stem-eval))))
             (new-opts (append own-opts opts))
            ) ;
        ;; 本层重定向引入的文件目标开启新作用域：命令自带的重定向遮蔽外层
        ;; 同目标（bash 语义），外层共享 fd 的追加记录不受其影响。
        (call-with-redirect-frame (redirect-scope-targets own-opts)
          (lambda ()
            (if (redirect-compound? cmd op new-opts)
              (eval-compound-with-output-port cmd new-opts)
              (sh-stem-eval-with-opts cmd new-opts)
            ) ;if
          ) ;lambda
        ) ;call-with-redirect-frame
      ) ;let*
    ) ;define

    ;; 安全检查只在公开入口（sh-stem-eval）做一次性全树扫描；
    ;; 内部递归求值不再重复检查，避免同一节点被检 O(深度) 次。
    (define (sh-stem-eval-with-opts stem opts)
      (unless (pair? stem)
        ;; 非 pair 输入是畸形 stem（字符串/数字等），静默返回成功
        ;; 会掩盖错误；明确报可读 value-error。
        (error 'value-error "gfsh: 非法 stem 节点（需为命令列表）" stem)
      ) ;unless
      (let ((op (car stem)) (args (cdr stem)))
        (case op
         ((noop) 0)
         ((sh-seq sh-group) (eval-seq args opts))
         ((sh-and) (eval-and args opts))
         ((sh-or) (eval-or args opts))
         ((sh-not) (if (= (sh-stem-eval-with-opts (car args) opts) 0) 1 0))
         ((sh-if)
          (if (= (sh-stem-eval-with-opts (car args) opts) 0)
            (sh-stem-eval-with-opts (cadr args) opts)
            (sh-stem-eval-with-opts (caddr args) opts)
          ) ;if
         ) ;
         ((sh-set) (sh-var-set! (car args) (cadr args)) 0)
         ((sh-for) (eval-for-loop (car args) (cdadr args) (caddr args) opts))
         ((sh-bg) (eval-bg (car args) opts))
         ((sh-out sh-append sh-err sh-in) (eval-redirect op args opts))
         ;; 外层重定向按 bash 作用于整条管道，先剥掉再交给 eval-pipe；
         ;; :stdout 仍由 opts 携带（只决定末级输出去向）。
         ((sh-pipe) (eval-pipe args (eval-pipe-outer-opts stem opts)))
         ;; gfsh：bash 子shell ( ... ) 的内部标记，在本进程求值并隔离 cwd；
         ;; 脚本文件执行统一由外部 gf sh 子命令（run-gfsh-cli）负责。
         ((gfsh) (eval-subshell args opts))
         ;; gf 始终作为普通外部命令派生，不再有特殊形式语义。
         ((gf) (eval-simple-command 'gf args opts sh-stem-eval))
         ((env) (eval-env-command args opts sh-stem-eval))
         (else (eval-simple-command op args opts sh-stem-eval))
        ) ;case
      ) ;let
    ) ;define

    (define (sh-stem-eval stem)
      (sh-check-safety! stem)
      ;; 顶层 shell 边界：捕获 exit 内建抛出的 gfsh-exit 异常，
      ;; 取其携带的退出码作为本次求值的最终退出码。
      (call-with-exit-boundary (lambda () (sh-stem-eval-with-opts stem '())))
    ) ;define

    ;; 读取文件中全部顶层节点：单节点原样返回，多节点包 sh-seq，
    ;; 空文件返回 (noop)。只 read 一次会静默丢弃后续节点。
    (define (sh-stem-read-all port)
      (let loop
        ((nodes '()))
        (let ((node (read port)))
          (if (eof-object? node)
            (cond ((null? nodes) '(noop))
                  ((null? (cdr nodes)) (car nodes))
                  (else (cons 'sh-seq (reverse nodes)))
            ) ;cond
            (loop (cons node nodes))
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (sh-stem-eval-file filename)
      (sh-stem-eval (call-with-input-file filename sh-stem-read-all))
    ) ;define

  ) ;begin
) ;define-library
