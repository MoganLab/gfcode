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
;; See the License for the specific language governing permissions and
;; limitations under the License.
;;

;; gfsh 简单命令分派：内建分派（cd/echo/type/command/exit/true/false/noop）
;; + 外部命令派生 + KEY=VAL 前缀赋值执行。
;;
;; `command` 内建命令本体（参数解析、-v/-V 查询、执行模式入口）已拆到
;; (liii gfsh builtin command) 子库。本库只保留通用分派与执行基础设施，
;; 并为子库注入执行模式的 dispatch 回调（封装标准 PATH 兜底命中走外部
;; 派生、其余走内建分派），打破 builtin command ↔ command 的循环依赖。
;;
;; `command` 内建语义要点（对照 bash 5.2 实测，详见子库）：
;; - 执行模式剥掉 command 前缀后按内层命令重新分派，内建仍在当前 shell
;;   生效（`command cd /` 保留 cwd 变更）。
;; - -v/-V 查询复用 (liii gfsh builtin type) 的分类与 PATH 查找。
;; - -p：当前 PATH 落空时用平台标准 PATH 兜底，不改动宿主环境变量。

(define-library (liii gfsh eval command)
  (import (scheme base)
    (scheme char)
    (scheme write)
    (srfi srfi-1)
    (srfi srfi-13)
    (liii os)
    (liii string)
    (liii subprocess)
    (liii subprocess run)
    (liii gfsh builtin)
    (liii gfsh builtin command)
    (liii gfsh builtin type)
    (liii gfsh builtin rm)
    (liii gfsh lookup)
    (liii gfsh scoop)
    (liii gfsh resolve)
    (liii gfsh state)
    (liii gfsh exit)
    (liii gfsh opts)
    (liii gfsh eval expand)
    (liii gfsh redirect-scope)
  ) ;import
  (export command-standard-path-executable eval-command-query
    eval-simple-command eval-env-command eval-external-command
  ) ;export
  (begin

    ;; 执行外部命令：子进程输出尽量直通终端以保留 TTY 颜色与行尾语义。
    ;; - 已显式重定向的流（opts 含 :stdout/:stderr）交由底层 run + opts 处理；
    ;; - 其余情况统一用 tee：子进程 stdout/stderr 既被底层捕获、又回显到
    ;;   父进程对应流。tee 在 TTY、管道、重定向三种场景下都能让输出可见，
    ;;   规避了 list 形式命令在 Windows 伪终端下走 os-call/inherit 时 stdout
    ;;   不直通的问题（见 4_1_ls.sh.stem 在 tmux 内无输出的复现）。
    (define (ensure-timeout opts)
      (if (opts-has? opts :timeout)
        opts
        (append opts (list :timeout (default-timeout)))
      ) ;if
    ) ;define

    (define (remove-stdout-opts opts)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) (reverse acc))
         ((memq (car rem) '(:stdout :stdout-mode)) (loop (cddr rem) acc))
         (else
           (loop (cddr rem) (cons (cadr rem) (cons (car rem) acc)))
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (eval-external-command full-cmd opts)
      (let ((head (and (pair? full-cmd) (car full-cmd))))
        (cond
         ((command-not-found? head)
          (sh-error-display (string-append "gfsh: " head ": command not found"))
          ;; 已知可由 scoop 提供的命令追加一行安装指引，方便用户一键装好。
          (let ((hint (sh-scoop-hint head)))
            (when hint
              (sh-error-display hint)
            ) ;when
          ) ;let
          127
         ) ;
         (else
           (let ((opts2 (ensure-timeout opts)))
             (cond
              ((and (eq? (opts-ref opts2 :stderr) 'stdout) (not (opts-has? opts2 :stdout)))
               ;; run 只返回退出码，2>&1 的合并文本仍在 stdout
               ;; 捕获值里；显式捕获并回显，避免序列中前一条
               ;; 外部命令的输出静默丢失。
               (let-values (((out err code) (%run-stdio full-cmd (append opts2 (list :stdout 'capture)))))
                 (display out)
                 code
               ) ;let-values
              ) ;
              ;; 复合命令已在内存中收集 stdout：捕获并回显，不能重复写盘。
              ((and (current-builtin-output-port) (opts-has? opts2 :stdout))
               (let ((capture-opts (scope-stream-opts (append (remove-stdout-opts opts2) (list :stdout 'capture)))
                     ) ;capture-opts
                    ) ;
                 (let-values (((out err code) (%run-stdio full-cmd capture-opts)))
                   (display out)
                   code
                 ) ;let-values
               ) ;let
              ) ;
              ((or (opts-has? opts2 :stdout) (opts-has? opts2 :stderr))
               ;; 用 %run-stdio 而非 run：run 会重建 opts 并丢弃
               ;; :stdout-mode/:stderr-mode，追加模式（>> 与分组内共享 fd
               ;; 的后续命令）会退化成截断写。
               (let ((stdio-opts (scope-stream-opts (inherit-unspecified-streams opts2))))
                 (let-values (((out err code) (%run-stdio full-cmd stdio-opts)))
                   code
                 ) ;let-values
               ) ;let
              ) ;
              (else
                (apply run (cons full-cmd (append opts2 (list :stdout 'tee :stderr 'tee))))
              ) ;else
             ) ;cond
           ) ;let
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; command 内建执行模式的分派回调：由 (liii gfsh builtin command) 的
    ;; eval-command 注入。std 为 -p 兜底命中的绝对路径或 #f；命中走外部
    ;; 派生，否则按内建/外部正常分派。封装在此处以打破与子库的循环依赖
    ;; （子库不 import 本库，故执行模式经此闭包回调到 eval-external-command
    ;; / eval-simple-command）。ev 仍传给 eval-simple-command 用于命令替换。
    (define (command-exec-dispatch head-name rest opts std ev)
      (if std
        (eval-external-command (cons std rest) opts)
        (eval-simple-command (string->symbol head-name) rest opts ev)
      ) ;if
    ) ;define

    ;; ev 为公开的 sh-stem-eval，内含安全扫描；展开参数时作为回调传入。
    (define (eval-simple-command cmd-sym args opts ev)
      (let ((expanded-args (expand-arg-list args ev)))
        (case cmd-sym
         ((cd) (eval-cd expanded-args))
         ((rm) (eval-external-command (rm-worker-command expanded-args) opts))
         ((echo)
          (eval-builtin-with-opts (lambda () (eval-echo expanded-args))
            (builtin-scope-opts opts)
          ) ;eval-builtin-with-opts
         ) ;
         ((type)
          (eval-builtin-with-opts (lambda () (eval-type expanded-args))
            (builtin-scope-opts opts)
          ) ;eval-builtin-with-opts
         ) ;
         ((command)
          (eval-command expanded-args
            opts
            ev
            (lambda (head-name rest opts2 std)
              (command-exec-dispatch head-name rest opts2 std ev)
            ) ;lambda
          ) ;eval-command
         ) ;
         ((exit) (eval-exit expanded-args))
         (([) (eval-bracket-test expanded-args opts))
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

    ;; `[` 内建：bash 中 `[` 是 test 命令的别名，`]` 只是末尾必填的
    ;; 装饰参数。去掉末尾 `]` 后把剩余参数转交给 test 命令执行，行为与
    ;; test 完全对齐。Windows 上没有独立 `[` 二进制，故以 builtin 形式实现。
    ;; - 末尾非 `]`：对齐 bash，报 `[: missing `]'`，退出码 2。
    ;; - test 本体不存在时由 eval-external-command 的 not-found 机制处理
    ;;   （scoop 表已登记 test → uutils-coreutils，提示一键安装）。
    ;; - 转交时透传 opts，重定向等与普通外部命令一致。
    (define (eval-bracket-test expanded-args opts)
      (cond ((null? expanded-args) (sh-error-display "gfsh: [: missing `]'") 2)
            ((not
               (and (string? (car (reverse expanded-args)))
                 (string=? (car (reverse expanded-args)) "]")
               ) ;and
             ) ;not
             (sh-error-display "gfsh: [: missing `]'")
             2
            ) ;
            (else
              (let ((test-args (reverse (cdr (reverse expanded-args)))))
                (eval-external-command (cons (sh-resolve-command-head "test") test-args) opts)
              ) ;let
            ) ;else
      ) ;cond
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
    ;; 赋值值先展开（FOO=$BAR），再收集到 :env。ev 为公开 sh-stem-eval。
    ;; env 自身的终止性选项：env 打印版本/帮助后直接退出，不执行子命令。
    ;; gfsh 的 env 只实现了 KEY=VAL 前缀赋值形式，无法重现这些选项，故派生真实
    ;; env 二进制，让用户看到与系统 env 一致的输出。只认跨实现（GNU/uutils）
    ;; 通用的长形式 --version/--help，短形式 -V/-h 在 GNU env 上不存在。
    ;; 无参数的裸 env 同样派生真实 env：POSIX 规定无参数时打印当前环境，gfsh
    ;; 不自实现该打印，派生让真实 env 完成。
    (define (env-terminating-option? word)
      (member word '("--version" "--help"))
    ) ;define

    ;; env 遇到终止性选项时：用全量展开后的原始参数派生给真实 env，
    ;; 避免前缀赋值被误当作子命令环境。
    (define (eval-env-terminating args opts ev)
      (eval-external-command (cons (sh-resolve-command-head "env") (expand-arg-list args ev))
        opts
      ) ;eval-external-command
    ) ;define

    ;; env 遇到首个非赋值项是子命令时：在临时环境上执行该子命令。
    (define (eval-env-subcommand expanded rem envs opts ev)
      (let ((cmd-sym (string->symbol expanded))
            (sub-args (cdr rem))
            (opts2
              (if (null? envs) opts (append opts (list :env (reverse envs))))
            ) ;opts2
           ) ;
        (eval-simple-command cmd-sym sub-args opts2 ev)
      ) ;let
    ) ;define

    (define (eval-env-command args opts ev)
      ;; 无参数的裸 env：POSIX 规定此时打印当前环境，gfsh 派生真实 env
      ;; 二进制完成打印。
      (if (null? args)
        (eval-env-terminating args opts ev)
        (let loop
          ((rem args) (envs '()))
          (if (null? rem)
            0
            (let* ((cur (car rem))
                   (expanded
                     (cond ((string? cur) cur)
                           ((symbol? cur) (symbol->string cur))
                           (else (sh-expand-arg cur (lambda (c) (eval-cmd-for-output c ev))))
                     ) ;cond
                   ) ;expanded
                   (assign (parse-env-assignment expanded))
                  ) ;
              (cond (assign (loop (cdr rem) (cons assign envs)))
                    ((env-terminating-option? expanded) (eval-env-terminating args opts ev))
                    (else (eval-env-subcommand expanded rem envs opts ev))
              ) ;cond
            ) ;let*
          ) ;if
        ) ;let
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
