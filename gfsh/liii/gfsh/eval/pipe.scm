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

;; 内存管道逐级串联：从 eval.scm 抽出的管道簇。
;;
;; 管道逐级串联（内存管道，与 run-pipe 语义一致）：每级 stdout 捕获为字符串
;; 作为下一级 :input。成员自带重定向（> >> 2> 2>&1 < <<）由 pipe-member->stage
;; 折算成该级 opts——run-pipe 不支持 per-stage 重定向，故 eval-pipe 自行逐级
;; 串联实现。外层重定向按 bash 作用于整条管道：:stderr/:stdin/:input 下发每级，
;; :stdout 只作用于末级输出。中途命令失败不短路，退出码取首个失败码（pipefail）。
;;
;; ev 由调用方传入（公开 sh-stem-eval），展开参数与重定向目标时作命令替换回调。

(define-library (liii gfsh eval pipe)
  (import (scheme base)
    (scheme write)
    (srfi srfi-1)
    (srfi srfi-13)
    (liii path)
    (liii subprocess)
    (liii subprocess run)
    (liii gfsh opts)
    (liii gfsh state)
    (liii gfsh eval expand)
    (liii gfsh redirect-scope)
    (liii gfsh eval redirect)
    (liii gfsh resolve)
    (liii gfsh builtin rm)
  ) ;import
  (export eval-pipe-node)
  (begin

    (define (stage-argv head args)
      (if (string=? head "rm")
        (rm-worker-command args)
        (cons (sh-resolve-command-head head) args)
      ) ;if
    ) ;define

    ;; env 的终止性选项：派生真实 env 二进制打印版本/帮助。只认跨实现
    ;; （GNU/uutils）通用的长形式 --version/--help（同 eval-env-command）。
    (define (env-terminating-option? word)
      (member word '("--version" "--help"))
    ) ;define

    ;; 展开管道成员：返回 (管道级 . 该级重定向opts)。管道级为命令 list
    ;; （简单命令，由 eval-pipe-stage 交给 %run-values）或 stem 节点
    ;; （sh-group 分组，由 eval-pipe-stage 在本进程求值）。
    ;; run-pipe 不支持 per-stage 重定向，故在这里把成员自带的重定向
    ;; 折算成该级 opts。剥完重定向后仍是其他组合子（sh-and/sh-pipe/gfsh
    ;; 子 shell 等）无法映射为单级子进程，明确报可读 value-error，
    ;; 而非在展开阶段抛难读的 unknown arg expansion node。
    ;; KEY=VAL 前缀拆为 :env，命令与其余参数继续按普通管道级展开。
    ;; 与 eval-env-command 一致，临时环境只传给当前子进程。
    ;; 裸 env（无参数）与终止选项（--version/--help）派生真实 env 二进制，
    ;; 由其打印环境/版本（POSIX 规定无参数 env 打印当前环境）。
    (define (env-pipe-member->stage args ev)
      (let loop
        ((rem args) (envs '()))
        (if (null? rem)
          ;; 无子命令：派生真实 env 打印当前环境（含已收集的临时环境）。
          (cons (stage-argv "env" '()) (list :env (reverse envs)))
          (let* ((expanded (sh-expand-arg (car rem) (lambda (cmd) (eval-cmd-for-output cmd ev))))
                 (idx (string-index expanded #\=))
                 (assign (and idx (> idx 0)))
                ) ;
            (cond
              (assign
                (loop (cdr rem)
                  (cons (cons (substring expanded 0 idx) (substring expanded (+ idx 1))) envs)
                ) ;loop
              ) ;assign
              ((env-terminating-option? expanded)
               ;; 终止选项：把整条 env（含已收集赋值）派生给真实 env 二进制。
               (cons (stage-argv "env" (expand-arg-list args ev)) (list :env (reverse envs)))
              ) ;
              (else
                (cons (stage-argv expanded (expand-arg-list (cdr rem) ev))
                  (list :env (reverse envs))
                ) ;cons
              ) ;else
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    ;; ev 为公开 sh-stem-eval，展开参数时作为回调传入。
    (define (pipe-member->stage c ev)
      (let ((cmd (unwrap-redirects c))
            (redir-opts (pipe-member-redirect-opts c (lambda (cmd) (eval-cmd-for-output cmd ev)))
            ) ;redir-opts
           ) ;
        (cond
         ((symbol? cmd)
          ;; 手写 stem 里的裸符号 command 等价于 (command)：按内建整节点交给
          ;; gf sh 子进程，避免被当成外部命令派生而误报 command not found。
          (if (eq? cmd 'command)
            (cons
              (list "gf" "sh" (with-output-to-string (lambda () (write (list cmd)))))
              redir-opts
            ) ;cons
            (cons (stage-argv (symbol->string cmd) '()) redir-opts)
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
          (cons (stage-argv (symbol->string (car cmd)) (expand-arg-list (cdr cmd) ev))
            redir-opts
          ) ;cons
         ) ;
         ;; ~/bin/tool 等波浪号命令头：展开后按外部命令派生（带路径
         ;; 的词不走内建/PATH 查找，与简单命令分派一致）。
         ((and (pair? cmd) (sh-tilde-head? (car cmd)))
          (cons
            (cons (sh-expand-command-head (car cmd) (lambda (c) (eval-cmd-for-output c ev)))
              (expand-arg-list (cdr cmd) ev)
            ) ;cons
            redir-opts
          ) ;cons
         ) ;
         ;; KEY=VAL cmd：解析为普通外部命令，并用 :env 传递前缀赋值。
         ((and (pair? cmd) (eq? (car cmd) 'env))
          (let ((stage (env-pipe-member->stage (cdr cmd) ev)))
            (cons (car stage) (merge-opts redir-opts (cdr stage)))
          ) ;let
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

    ;; 管道外层重定向节点（(sh-err f (sh-pipe ...))）折算为管道级 opts：
    ;; stderr/stdin 类选项由 eval-pipe 下发给每一级，stdout 类选项只作用于
    ;; 末级输出。外层包裹必须先剥掉，否则会被当成末级成员的重定向，
    ;; 使中途级的 stderr/stdin 丢失。ev 为公开 sh-stem-eval。
    (define (eval-pipe-outer-opts stem opts ev)
      (if (redirect-node? stem)
        (eval-pipe-outer-opts (caddr stem)
          (append (redirect-opts (car stem)
                    (cadr stem)
                    (lambda (cmd) (eval-cmd-for-output cmd ev))
                  ) ;redirect-opts
            opts
          ) ;append
          ev
        ) ;eval-pipe-outer-opts
        opts
      ) ;if
    ) ;define

    (define (eval-pipe cmds opts ev)
      (let* ((timeout (or (opts-ref opts :timeout) (default-timeout)))
             (out (opts-ref opts :stdout))
             ;; 外层 stderr/stdin 缺省：每级都适用，成员自带的同名选项优先。
             ;; :stdout 不入此表，它只决定末级输出的去向。
             (outer-opts (filter-opts opts '(:stderr :stderr-mode :stdin :input)))
             (stages (map (lambda (c) (pipe-member->stage c ev)) cmds))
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

    ;; 管道节点入口：先剥外层重定向折算为管道级 opts，再逐级串联。
    ;; 把 eval-pipe-outer-opts 收进模块内，减少一个导出。ev 为公开 sh-stem-eval。
    (define (eval-pipe-node stem opts ev)
      (eval-pipe (cdr stem) (eval-pipe-outer-opts stem opts ev) ev)
    ) ;define

  ) ;begin
) ;define-library
