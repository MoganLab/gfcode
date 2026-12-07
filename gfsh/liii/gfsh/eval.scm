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
    (scheme char)
    (scheme write)
    (scheme file)
    (scheme read)
    (liii os)
    (liii path)
    (liii string)
    (liii subprocess)
    (liii subprocess run)
    (liii either)
    (srfi srfi-1)
    (liii gfsh builtin)
    (liii gfsh state)
    (liii gfsh resolve)
    (liii gfsh type)
  ) ;import
  (export sh-stem-eval sh-stem-eval-file sh-stem-read-all)
  (begin

    (define (tokenize-output str)
      (let ((len (string-length str)))
        (let loop
          ((pos 0) (words '()))
          (cond ((>= pos len) (reverse words))
                ((char-whitespace? (string-ref str pos)) (loop (+ pos 1) words))
                (else
                  (let find-end
                    ((p pos))
                    (if (or (>= p len) (char-whitespace? (string-ref str p)))
                      (loop p (cons (substring str pos p) words))
                      (find-end (+ p 1))
                    ) ;if
                  ) ;let
                ) ;else
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    ;; 命令替换用 run-either 内存捕获 stdout，不再经由 cwd 下可预测名的
    ;; 临时文件（符号链接风险、嵌套同秒同名冲突、抛错时泄漏）。
    ;; 内建命令不经子进程，用 with-output-to-string 改绑输出流捕获
    ;; （s7 的 current-output-port 非 R7RS parameter，不能 parameterize）。
    ;; 无显式输入时 stdin 默认隔离（isolated-stdin-mode）：命令实际读取
    ;; 交互 stdin 时底层抛 'stdin-read，统一转为可读 io-error。
    (define stdin-read-message
      (string-append "gfsh: interactive stdin is disabled to prevent indefinite blocking in the agent bash tool.\n"
        "Do not retry unchanged; provide input using a pipe or input redirection, or use a\n"
        "command-specific option such as `sudo -n` or `apt-get -y`, then retry."
      ) ;string-append
    ) ;define

    (define (raise-stdin-read-error!)
      (error 'io-error stdin-read-message)
    ) ;define

    ;; 'stdin-read 转 io-error，其余异常原样重抛。
    (define (with-stdin-read-report thunk)
      (catch #t
        thunk
        (lambda args
          (if (eq? (car args) 'stdin-read) (raise-stdin-read-error!) (apply error args))
        ) ;lambda
      ) ;catch
    ) ;define

    (define (eval-cmd-for-output cmd)
      ;; bash 语义：命令替换结果剔除尾部换行（含 Windows 的 \r\n）
      (string-trim-right
        (if (and (pair? cmd) (memq (car cmd) '(cd echo type true false noop)))
          (with-output-to-string (lambda () (sh-stem-eval cmd)))
          (let* ((full-cmd
                   (if (pair? cmd)
                     (cons (sh-resolve-command-head (symbol->string (car cmd)))
                       (expand-arg-list (cdr cmd))
                     ) ;cons
                     (list (sh-resolve-command-head (symbol->string cmd)))
                   ) ;if
                 ) ;full-cmd
                 (res
                   (with-stdin-read-report (lambda ()
                                             (run-either full-cmd
                                               :stdin   (isolated-stdin-mode)
                                               :stdout  'capture
                                               :timeout (default-timeout)
                                             ) ;run-either
                                           ) ;lambda
                   ) ;with-stdin-read-report
                 ) ;res
                ) ;
            (if (either-right? res)
              (to-right res)
              ;; 失败时与 bash 一致：取已产生的 stdout，stderr 回显
              (let ((err (to-left res)))
                (display (process-error-stderr err) *stderr*)
                (process-error-stdout err)
              ) ;let
            ) ;if
          ) ;let*
        ) ;if
        char-whitespace?
      ) ;string-trim-right
    ) ;define

    (define (eval-and-split-output cmd)
      (tokenize-output (eval-cmd-for-output cmd))
    ) ;define

    (define (expand-arg-list args)
      (let loop
        ((rem args) (acc '()))
        (if (null? rem)
          (reverse acc)
          (let ((arg (car rem)))
            (if (and (pair? arg) (eq? (car arg) 'sh-cmd))
              (let ((words (eval-and-split-output (cadr arg))))
                (loop (cdr rem) (append (reverse words) acc))
              ) ;let
              (loop (cdr rem) (cons (sh-expand-arg arg eval-cmd-for-output) acc))
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; 查询 opts plist 中某 key 的值，未声明返回 #f。
    (define (opts-ref opts key)
      (let loop
        ((rem opts))
        (cond
         ((or (null? rem) (null? (cdr rem))) #f)
         ((eq? (car rem) key) (cadr rem))
         (else (loop (cddr rem)))
        ) ;cond
      ) ;let
    ) ;define

    ;; 检查 opts plist 中是否已声明某 key。
    (define (opts-has? opts key)
      (let loop
        ((rem opts))
        (and (pair? rem) (pair? (cdr rem)) (or (eq? (car rem) key) (loop (cddr rem))))
      ) ;let
    ) ;define

    ;; 执行外部命令：子进程输出尽量直通终端以保留 TTY 颜色与行尾语义。
    ;; - 已显式重定向的流（opts 含 :stdout/:stderr）交由底层 run + opts 处理；
    ;; - 其余情况统一用 tee：子进程 stdout/stderr 既被底层捕获、又回显到
    ;;   父进程对应流。tee 在 TTY、管道、重定向三种场景下都能让输出可见，
    ;;   规避了 list 形式命令在 Windows 伪终端下走 os-call/inherit 时 stdout
    ;;   不直通的问题（见 4_1_ls.sh.stem 在 tmux 内无输出的复现）。
    ;; 默认子进程超时（秒）：防止外部命令挂起永久阻塞 Agent 后端。
    ;; 可用 GFSH_TIMEOUT 环境变量覆盖；opts 已声明 :timeout 时不叠加。
    (define (default-timeout)
      (let ((v (getenv "GFSH_TIMEOUT")))
        (if (and v (string->number v)) (string->number v) 3600)
      ) ;let
    ) ;define

    (define (ensure-timeout opts)
      (if (opts-has? opts :timeout)
        opts
        (append opts (list :timeout (default-timeout)))
      ) ;if
    ) ;define

    (define (has-explicit-stdin? opts)
      (or (opts-has? opts :stdin) (opts-has? opts :input))
    ) ;define

    ;; gfsh 用于 Agent 工具调用时，没有可向子进程转交的外部交互输入，
    ;; 无显式输入的最外层命令必须隔离宿主 stdin。POSIX 用 'guard：底层
    ;; 写入哨兵字节并监控，只有实际读取交互 stdin 的命令才报错，不读取
    ;; 的 git/ls 等不受影响；Windows 上 goldfish 18.11.76 的 guard 哨兵
    ;; 探测失效（PeekNamedPipe 需读端句柄，写端探测恒失败），退回 'null
    ;; 立即 EOF，读取 stdin 的命令不会挂起。不改写任何命令 argv。
    (define (isolated-stdin-mode)
      (if (os-windows?) 'null 'guard)
    ) ;define

    (define (ensure-isolated-stdin opts)
      (if (has-explicit-stdin? opts)
        opts
        (append opts (list :stdin (isolated-stdin-mode)))
      ) ;if
    ) ;define

    (define (eval-external-command full-cmd opts)
      (let* ((opts2 (ensure-timeout (ensure-isolated-stdin opts)))
             (run-cmd
               (lambda ()
                 (if (or (opts-has? opts2 :stdout) (opts-has? opts2 :stderr))
                   (apply run (cons full-cmd opts2))
                   (apply run (cons full-cmd (append opts2 (list :stdout 'tee :stderr 'tee))))
                 ) ;if
               ) ;lambda
             ) ;run-cmd
            ) ;
        (with-stdin-read-report run-cmd)
      ) ;let*
    ) ;define

    (define (eval-simple-command cmd-sym args opts)
      (let ((expanded-args (expand-arg-list args)))
        (case cmd-sym
         ((cd) (eval-cd expanded-args))
         ((echo) (eval-builtin-with-opts (lambda () (eval-echo expanded-args)) opts))
         ((type) (eval-builtin-with-opts (lambda () (eval-type expanded-args)) opts))
         ((true noop) 0)
         ((false) 1)
         (else
           (eval-external-command (cons (sh-resolve-command-head (symbol->string cmd-sym)) expanded-args)
             opts
           ) ;eval-external-command
         ) ;else
        ) ;case
      ) ;let
    ) ;define

    ;; 前缀赋值 KEY=VAL 拆为 ("KEY" . "VAL")；非赋值返回 #f。
    (define (parse-env-assignment str)
      (and (string? str)
        (let ((idx (string-index str #\=)))
          (and idx
            (> idx 0)
            (cons (substring str 0 idx) (substring str (+ idx 1) (string-length str)))
          ) ;and
        ) ;let
      ) ;and
    ) ;define

    ;; spec 4.5：KEY=VAL cmd 的前缀赋值是 cmd 的临时环境变量，
    ;; 经 :env 选项传给子进程，不污染宿主环境。
    ;; 赋值值先展开（FOO=$BAR），再收集到 :env。
    (define (eval-env-command args opts)
      (let loop
        ((rem args) (envs '()))
        (if (null? rem)
          0
          (let* ((cur (car rem))
                 (expanded (cond ((string? cur) cur)
                                 ((symbol? cur) (symbol->string cur))
                                 (else (sh-expand-arg cur eval-cmd-for-output))
                           ) ;cond
                 ) ;expanded
                 (assign (parse-env-assignment expanded))
                ) ;
            (if assign
              (loop (cdr rem) (cons assign envs))
              (let ((cmd-sym (string->symbol expanded))
                    (sub-args (cdr rem))
                    (opts2
                      (if (null? envs) opts (append opts (list :env (reverse envs))))
                    ) ;opts2
                   ) ;
                (eval-simple-command cmd-sym sub-args opts2)
              ) ;let
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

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
        ((cur (expand-arg-list raw-items)) (last-code 0))
        (if (null? cur)
          last-code
          (begin
            (sh-var-set! var (car cur))
            (loop (cdr cur) (sh-stem-eval-with-opts body opts))
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

    ;; gf 是特殊形式仅针对 (gf "sh" ...)（在本进程求值 stem）；
    ;; 其余 gf 子命令（gf --version、gf doc 等）就是普通外部命令，
    ;; 可出现在管道/命令替换/后台等任何简单命令位置。
    (define (gf-subshell-node? c)
      (and (pair? c) (eq? (car c) 'gf) (pair? (cdr c)) (equal? (cadr c) "sh"))
    ) ;define

    ;; 管道成员只允许简单命令；被重定向/组合子包裹的成员（如
    ;; a | b > f 解析出的 (sh-out f (b))）无法映射到 run-pipe，
    ;; 明确报错而非在展开阶段抛难读的 unknown arg expansion node。
    ;;
    ;; 例外：成员为 (sh-err 'stdout inner)（即 bash 的 2>&1）合法且
    ;; 高频，run-pipe 不支持 per-stage 重定向，这里把这类成员标记为
    ;; "需合并 stderr"，交由 eval-pipe 单独跑掉再把输出喂给下游管道。
    (define (pipe-member->command c)
      (cond
       ((symbol? c) (list (sh-resolve-command-head (symbol->string c))))
       ((and (pair? c)
          (symbol? (car c))
          (or (not (sh-special-form? (car c))) (eq? (car c) 'gf))
          (not (gf-subshell-node? c))
        ) ;and
        (cons (sh-resolve-command-head (symbol->string (car c)))
          (expand-arg-list (cdr c))
        ) ;cons
       ) ;
       (else (error 'value-error "gfsh: 管道成员不支持重定向或组合子包裹" c)
       ) ;else
      ) ;cond
    ) ;define

    ;; 判定成员是否为 (sh-err 'stdout inner) / (sh-err (quote stdout) inner)。
    ;; 仅这一种重定向包裹合法（2>&1 把本命令 stderr 合并进自身 stdout），
    ;; 其余重定向（sh-out/sh-append/sh-err 到文件、sh-in）仍由
    ;; pipe-member->command 的 else 分支拒绝。
    (define (pipe-member-stderr-merge? c)
      (and (pair? c)
        (eq? (car c) 'sh-err)
        (pair? (cdr c))
        (or (eq? (cadr c) 'stdout) (equal? (cadr c) ''stdout))
        (pair? (cddr c))
      ) ;and
    ) ;define

    ;; 取 (sh-err 'stdout inner) 的 inner 命令节点。
    (define (pipe-member-stderr-merge-inner c)
      (caddr c)
    ) ;define

    (define (sh-special-form? sym)
      (memq sym
        '(sh-and sh-or sh-seq sh-not sh-if sh-pipe sh-bg sh-set sh-for sh-out
           sh-append sh-err sh-in gf env noop)
      ) ;memq
    ) ;define

    ;; 管道单级执行：stdout 捕获为字符串喂下一级；stderr 按 bash 语义
    ;; 实时直通终端（tee），仅显式 2>&1（merge-stderr?）时合并进 stdout。
    ;; 返回 (stdout文本 . 退出码)；退出码交由 eval-pipe 累计首个失败码。
    ;; 首级（first?）无显式输入时隔离宿主 stdin；guarded stdin 被实际
    ;; 读取时 %run-values 结算为 -3（不抛异常，区别于 run/run-either），
    ;; 这里统一转 io-error；后续各级 :input 接上一级 stdout，不传 :stdin
    ;; （底层显式 :stdin 与 :input 互斥）。
    (define (eval-pipe-stage cmd-list input merge-stderr? timeout first? stdin-opts)
      (let-values (((out err code)
                    (apply %run-values
                      (cons cmd-list
                        (append (if input (list :input input) (if first? stdin-opts '()))
                          (list :timeout timeout :stdout 'capture :stderr (if merge-stderr? 'stdout 'tee))
                        ) ;append
                      ) ;cons
                    ) ;apply
                   ) ;
                  ) ;
        (when (= code -3)
          (raise-stdin-read-error!)
        ) ;when
        (cons out code)
      ) ;let-values
    ) ;define

    ;; 管道逐级串联（内存管道，与 run-pipe 语义一致）：每级 stdout
    ;; 捕获为字符串作为下一级 :input。在此之上支持 bash 的 2>&1：成员
    ;; 为 (sh-err 'stdout inner) 时，该级单独设 :stderr 'stdout，把
    ;; stderr 合并进 stdout 再喂下游——run-pipe 不支持 per-stage 重定向，
    ;; 故 eval-pipe 自行逐级串联实现。
    ;; 末端 stdout 按 opts :stdout 写文件/丢弃/回显；
    ;; 中途命令失败时不短路：其 stdout 仍喂下游（head 等可照常截断显示），
    ;; stderr 已实时直通，退出码取首个失败码（pipefail 语义），全成功为 0。
    (define (eval-pipe cmds opts)
      (let* ((timeout (default-timeout))
             (out (opts-ref opts :stdout))
             ;; 只取 stdin 相关键：外层 :stdout 等重定向属于整条管道
             ;; 的末端输出，泄漏进单级会把首级 stdout 写进目标文件并
             ;; 捕获到空串。
             (stdin-opts
               (cond ((opts-has? opts :stdin) (list :stdin (opts-ref opts :stdin)))
                     ((opts-has? opts :input) (list :input (opts-ref opts :input)))
                     (else (list :stdin (isolated-stdin-mode)))
               ) ;cond
             ) ;stdin-opts
            ) ;
        ;; 把每个成员展开为 (命令list . 需合并stderr?) 二元组。
        (define (expand-member c)
          (if (pipe-member-stderr-merge? c)
            (cons (pipe-member->command (pipe-member-stderr-merge-inner c)) #t)
            (cons (pipe-member->command c) #f)
          ) ;if
        ) ;define
        (let loop
          ((stages (map expand-member cmds))
           (input #f)
           (last-text #f)
           (fail-code #f)
           (first? #t)
          ) ;
          (if (null? stages)
            ;; 末端 stdout（last-text）按 opts :stdout 写文件/丢弃/回显；
            ;; 中途有命令失败也照常输出（bash 语义：失败命令的 stdout
            ;; 仍流向下游，head 等下游能照常截断显示）。
            (begin
              (cond
               ((string? out)
                (if (eq? (opts-ref opts :stdout-mode) 'append)
                  (path-append-text out last-text)
                  (path-write-text out last-text)
                ) ;if
               ) ;
               ((eq? out 'discard) #f)
               (else (display last-text))
              ) ;cond
              (or fail-code 0)
            ) ;begin
            (let* ((stage (car stages))
                   (res (eval-pipe-stage (car stage) input (cdr stage) timeout first? stdin-opts))
                   (code (cdr res))
                   (next-fail
                     (or fail-code (and (not (zero? code)) code))
                   ) ;next-fail
                  ) ;
              ;; 不短路：失败级 stdout 仍喂给下游，使 head 等下游可见；
              ;; 记下首个失败退出码，跑完所有级后返回（pipefail 语义）。
              (loop (cdr stages) (car res) (car res) next-fail #f)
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

    ;; 后台派生：显式 :stdin 原样传递；:input 由 process-spawn 的独立
    ;; 写线程异步写入并关闭写端（子进程读到 EOF）；其余一律 null，
    ;; 不继承宿主 stdin。后台不等待、无法监控 guard 读取，不用 guard。
    (define (bg-spawn full-cmd opts)
      (cond ((opts-has? opts :stdin) (process-spawn full-cmd :stdin (opts-ref opts :stdin)))
            ((opts-has? opts :input) (process-spawn full-cmd :input (opts-ref opts :input)))
            (else (process-spawn full-cmd :stdin 'null))
      ) ;cond
    ) ;define

    ;; sh-bg：简单命令直接异步派生；组合子（spec 4.4 的 A && B &）
    ;; 序列化为 stem 交给 gf sh 子进程整体后台执行，不再展开阶段崩溃。
    (define (eval-bg cmd opts)
      (reap-bg-processes!)
      (let ((full-cmd
              (cond
               ((and (pair? cmd) (symbol? (car cmd)) (not (sh-special-form? (car cmd))))
                (cons (sh-resolve-command-head (symbol->string (car cmd)))
                  (expand-arg-list (cdr cmd))
                ) ;cons
               ) ;
               ((and (pair? cmd) (sh-special-form? (car cmd)))
                (list "gf" "sh" (with-output-to-string (lambda () (write cmd))))
               ) ;
               (else (error 'value-error "gfsh: sh-bg 操作数必须是命令节点" cmd))
              ) ;cond
            ) ;full-cmd
           ) ;
        (set! *bg-processes* (cons (bg-spawn full-cmd opts) *bg-processes*))
        0
      ) ;let
    ) ;define

    ;; 子 shell 在本进程求值，cwd 变化不得外泄：用 dynamic-wind
    ;; 保证中途抛错（如安全拦截、非法节点）时也能恢复原 cwd。
    ;; 注：变量隔离需派生子进程（spec 4.7），属待实现的架构改造。
    (define (eval-subshell cmds opts)
      (let ((orig-cwd (getcwd)))
        (dynamic-wind (lambda () #f)
          (lambda () (eval-seq cmds opts))
          (lambda () (chdir orig-cwd))
        ) ;dynamic-wind
      ) ;let
    ) ;define

    ;; 重定向目标先展开（> $OUT 里的 sh-ref/sh-concat）再交给底层；
    ;; 特殊目标（'stdout、(quote stdout)、(sh-heredoc ...)）保留原样。
    (define (expand-redirect-target target)
      (cond ((symbol? target) target)
            ((and (pair? target) (memq (car target) ''sh-heredoc)) target)
            ((or (string? target) (pair? target))
             (sh-expand-arg target eval-cmd-for-output)
            ) ;
            (else (error 'value-error "gfsh: 非法重定向目标" target))
      ) ;cond
    ) ;define

    ;; Windows 没有 /dev/null 设备文件：按字面路径落盘会在 cwd 下
    ;; 误建 dev/null（或 .\dev\null）垃圾文件，映射为底层 'discard。
    ;; Unix 上保留真实设备路径；NUL 仅在 Windows 识别（大小写不敏感），
    ;; 避免吞掉 Unix 上名为 NUL 的普通文件。
    (define (null-device-target? target)
      (and (string? target)
        (let ((t (string-downcase target)))
          (cond ((os-windows?)
                 (or (string=? t "/dev/null") (string=? t "nul") (string=? t "\\dev\\null"))
                ) ;
                (else (string=? t "/dev/null"))
          ) ;cond
        ) ;let
      ) ;and
    ) ;define

    (define (eval-redirect op args opts)
      (let* ((raw-target (expand-redirect-target (car args)))
             (target (if (null-device-target? raw-target) 'discard raw-target))
             (cmd (cadr args))
            ) ;
        (let ((redir-opts
                (case op
                 ((sh-out) (list :stdout target))
                 ((sh-append) (list :stdout target :stdout-mode 'append))
                 ((sh-err)
                  (if (or (eq? target 'stdout) (equal? target ''stdout))
                    (list :stderr 'stdout)
                    (list :stderr target)
                  ) ;if
                 ) ;
                 ((sh-in)
                  (cond
                   ((and (pair? target) (eq? (car target) 'sh-heredoc))
                    (list :input (cadr target))
                   ) ;
                   ((eq? target 'discard) (list :stdin 'null))
                   (else (list :stdin target))
                  ) ;cond
                 ) ;
                ) ;case
              ) ;redir-opts
             ) ;
          (sh-stem-eval-with-opts cmd (append redir-opts opts))
        ) ;let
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
         ((sh-seq) (eval-seq args opts))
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
         ((sh-pipe) (eval-pipe args opts))
         ((gf)
          (if (and (pair? args) (equal? (car args) "sh"))
            (let ((sh-args (cdr args)))
              (if (and (pair? sh-args) (string? (car sh-args)))
                (let ((file (car sh-args)))
                  (if (file-exists? file)
                    (sh-stem-eval-file file)
                    (begin
                      (sh-error-display (string-append "gfsh: gf sh: 脚本文件不存在: " file))
                      1
                    ) ;begin
                  ) ;if
                ) ;let
                (eval-subshell sh-args opts)
              ) ;if
            ) ;let
            (eval-simple-command 'gf args opts)
          ) ;if
         ) ;
         ((env) (eval-env-command args opts))
         (else (eval-simple-command op args opts))
        ) ;case
      ) ;let
    ) ;define

    (define (sh-stem-eval stem)
      (sh-check-safety! stem)
      (sh-stem-eval-with-opts stem '())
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
