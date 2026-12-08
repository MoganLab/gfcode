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
    (liii gfsh lookup)
    (liii gfsh type)
    (liii gfsh command)
    (liii gfsh scoop)
    (liii gfsh exit)
    (liii gfsh redirect-entry)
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
    ;; 命令头统一转字符串：command -p 兜底命中时命令头已是绝对路径字符串。
    (define (head->string head)
      (cond ((symbol? head) (symbol->string head))
            ((string? head) head)
            (else (error 'value-error "gfsh: 命令头必须是符号或字符串" head))
      ) ;cond
    ) ;define

    ;; 命令替换里的 command：执行模式剥掉前缀后按内层命令求值（外层仍走
    ;; 子进程捕获 stdout），并补做安全扫描，防止 $(command rm ...) 绕过
    ;; sh-check-safety! 的按节点头黑名单；查询/帮助/无命令名/无效选项整体
    ;; 在本进程求值（command-parse-args 是纯函数，不会重复输出）。
    (define (eval-command-for-output cmd)
      (let-values (((status mode p? names message) (command-parse-args (cdr cmd))))
        (cond ((not (= status 0)) (sh-error-display message) "")
              ((and (eq? mode 'exec) (pair? names))
               (let ((expanded (expand-arg-list names)))
                 (if (null? expanded)
                   ""
                   (let ((head-name (car expanded)) (rest (cdr expanded)))
                     (sh-check-safety! (cons (string->symbol head-name) rest))
                     (eval-cmd-for-output (cons (or (command-standard-head head-name p?) (string->symbol head-name)) rest)
                     ) ;eval-cmd-for-output
                   ) ;let
                 ) ;if
               ) ;let
              ) ;
              (else (with-output-to-string (lambda () (sh-stem-eval cmd))))
        ) ;cond
      ) ;let-values
    ) ;define

    (define (eval-cmd-for-output cmd)
      ;; bash 语义：命令替换结果剔除尾部换行（含 Windows 的 \r\n）
      (string-trim-right
        (cond
         ((and (pair? cmd) (eq? (car cmd) 'command)) (eval-command-for-output cmd))
         ((and (pair? cmd) (memq (car cmd) '(cd echo type true false noop exit)))
          (with-output-to-string (lambda () (sh-stem-eval cmd)))
         ) ;
         (else
           (let* ((full-cmd
                    (if (pair? cmd)
                      (cons (sh-resolve-command-head (head->string (car cmd)))
                        (expand-arg-list (cdr cmd))
                      ) ;cons
                      (list (sh-resolve-command-head (head->string cmd)))
                    ) ;if
                  ) ;full-cmd
                  (res (run-either full-cmd :stdout 'capture :timeout (default-timeout)))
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
         ) ;else
        ) ;cond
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

    ;; 判定命令头是否为裸名（无路径分隔符、非 Windows 盘符前缀）。
    ;; 与 resolve.scm 的 bare-command-name? 语义一致，复用 lookup 的
    ;; path-with-dir?（已导出），避免重复实现跨平台判断。
    (define (bare-head? head)
      (and (string? head) (not (path-with-dir? head)))
    ) ;define

    ;; 裸名命令在 PATH 中无可执行文件时判定为未找到。命中会经 resolve
    ;; 解析为绝对路径（此时 head 已带路径、bare-head? 为 #f），故此处
    ;; 只需对仍为裸名的 head 查一次 PATH：落空即报 command not found + 127，
    ;; 对齐 bash 语义，避免把底层 CreateProcess 的 -2（无符号 4294967294）
    ;; 原样抛给上层。
    (define (command-not-found? head)
      (and (bare-head? head) (null? (find-executables-in-path head #f)))
    ) ;define

    ;; -p 兜底：当前 PATH 落空时改用平台标准 PATH 解析出的绝对路径作命令头；
    ;; 未启用 -p、已含路径或标准 PATH 也落空时返回 #f，交常规解析。
    (define (command-standard-head head p?)
      (and p? (command-not-found? head) (command-standard-path-executable head))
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

    ;; command 内建：查询模式（-v/-V）与 --help 在本进程求值并遵循重定向；
    ;; 执行模式剥掉前缀后重新分派（内建仍在当前 shell 生效），并补做安全
    ;; 扫描，防止 `command rm` 绕过 sh-check-safety! 的按节点头黑名单。
    (define (eval-command args opts)
      (let-values (((status mode p? names message) (command-parse-args args)))
        (cond ((not (= status 0)) (sh-error-display message) status)
              ((eq? mode 'help)
               (eval-builtin-with-opts (lambda () (display message) 0)
                 (builtin-scope-opts opts)
               ) ;eval-builtin-with-opts
              ) ;
              ((memq mode '(v V))
               (eval-builtin-with-opts (lambda () (eval-command-query names mode p?))
                 (builtin-scope-opts opts)
               ) ;eval-builtin-with-opts
              ) ;
              ((null? names) 0)
              (else
                (let ((head-name (car names)) (rest (cdr names)))
                  (sh-check-safety! (cons (string->symbol head-name) rest))
                  (let ((std (command-standard-head head-name p?)))
                    (if std
                      (eval-external-command (cons std rest) opts)
                      (eval-simple-command (string->symbol head-name) rest opts)
                    ) ;if
                  ) ;let
                ) ;let
              ) ;else
        ) ;cond
      ) ;let-values
    ) ;define

    (define (eval-simple-command cmd-sym args opts)
      (let ((expanded-args (expand-arg-list args)))
        (case cmd-sym
         ((cd) (eval-cd expanded-args))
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
         ((command) (eval-command expanded-args opts))
         ((exit) (eval-exit expanded-args))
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

    ;; 重定向包裹节点？bash 文法里管道成员只能是简单命令，故这些
    ;; 节点的第三个元素就是被包裹的命令。
    (define (redirect-node? node)
      (and (pair? node)
        (memq (car node) '(sh-out sh-append sh-err sh-in))
        (pair? (cdr node))
        (pair? (cddr node))
      ) ;and
    ) ;define

    ;; 剥掉外层的重定向包裹，取出真正要执行的命令节点。
    (define (unwrap-redirects node)
      (if (redirect-node? node) (unwrap-redirects (caddr node)) node)
    ) ;define

    ;; 取 opts plist 中指定 key 的子集（保持原顺序）。
    (define (filter-opts opts keys)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) (reverse acc))
         ((memq (car rem) keys) (loop (cddr rem) (cons (cadr rem) (cons (car rem) acc))))
         (else (loop (cddr rem) acc))
        ) ;cond
      ) ;let
    ) ;define

    ;; 重定向节点 → 底层流选项。空设备（/dev/null、NUL）映射来的
    ;; 'discard 对 stdout/stderr 直接可用，stdin 则用底层的 'null。
    (define (stream-opt key target)
      (if (and (eq? target 'discard) (eq? key :stdin))
        (list :stdin 'null)
        (list key target)
      ) ;if
    ) ;define

    ;; 收集成员自带的重定向 opts（> >> 2> 2>&1 < <<）。
    ;; 不同 fd（如 2> e > o）互不冲突，opts key 天然不重叠；同 fd 重复时
    ;; 外层（bash 里靠后写的）整组覆盖内层，连带 :stdout-mode 等
    ;; 模式选项一起替换，不会留下内层的 append 模式。
    (define (pipe-member-redirect-opts node)
      (if (redirect-node? node)
        (merge-redirect-opts (redirect-opts (car node) (cadr node))
          (pipe-member-redirect-opts (caddr node))
        ) ;merge-redirect-opts
        '()
      ) ;if
    ) ;define

    ;; opts plist 按键覆盖合并（base 优先，fallback 补缺），保持 base 顺序。
    ;; 底层 %keyword-value 取首个 key，故不能直接 append 两份 opts：
    ;; 内层的 :stdout-mode 'append 会串到外层的覆盖写上（bash 里同一 fd
    ;; 靠后写的重定向生效，AST 里靠后写的在外层）。
    (define (merge-opts base fallback)
      (let loop
        ((rem fallback) (acc base))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((opts-has? base (car rem)) (loop (cddr rem) acc))
         (else
           (loop (cddr rem) (append acc (list (car rem) (cadr rem))))
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 重定向的主选项 → 模式选项。模式必须跟随主选项一起覆盖，
    ;; 否则内层的 :stdout-mode 'append 会串到外层的覆盖写上。
    (define (opts-mode-key key)
      (cond ((eq? key :stdout) :stdout-mode)
            ((eq? key :stderr) :stderr-mode)
            (else #f)
      ) ;cond
    ) ;define

    ;; 按 fd 覆盖合并重定向 opts：base（外层/bash 里靠后写的）优先，
    ;; 同 fd 的 fallback（内层）主选项与模式选项整组不生效，与 bash 一致。
    (define (merge-redirect-opts base fallback)
      (let loop
        ((rem fallback) (acc base))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((opts-has? base (or (opts-mode-key (car rem)) (car rem)))
          (loop (cddr rem) acc)
         ) ;
         (else
           (loop (cddr rem) (append acc (list (car rem) (cadr rem))))
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 重定向作用域栈（最内层在前）：每帧登记本层重定向节点引入的文件目标
    ;; 及其是否已落盘。bash 里 { A; B; } 2> f 在重定向建立时就打开（截断）
    ;; 目标，整组共享同一个已打开的 fd；而 gfsh 逐条命令独立派生——若每条都
    ;; 按 2> 的截断模式重新打开同一文件，后一条会抹掉前一条的输出（顺序相关
    ;; 异常）。故在作用域入口按模式预置目标，并记下已落盘的目标，其后的同目标
    ;; 命令改用追加模式。
    ;; 查找只认「声明该目标的最内层帧」，故命令自带的重定向会遮蔽外层同目标，
    ;; 与 bash「靠后写的重定向独立生效」一致。
    (define %redirect-frames '())

    ;; 本层重定向引入的文件目标及是否覆盖写（> / 2> 为 truncate，>> 为 append）。
    (define (redirect-scope-targets opts)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) (reverse acc))
         ((and (opts-mode-key (car rem)) (string? (cadr rem)))
          (loop (cddr rem)
            (cons
              (make-redirect-entry (cadr rem)
                (not
                  (eq? (opts-ref opts (opts-mode-key (car rem))) 'append)
                ) ;not
              ) ;make-redirect-entry
              acc
            ) ;cons
          ) ;loop
         ) ;
         (else (loop (cddr rem) acc))
        ) ;cond
      ) ;let
    ) ;define

    (define (call-with-redirect-frame targets thunk)
      (let ((saved %redirect-frames))
        (dynamic-wind
          (lambda ()
            ;; 覆盖写目标在重定向建立时即截断（bash 在此刻打开 fd），
            ;; 组内后续命令一律追加，整组内容不互相覆盖。
            (for-each
              (lambda (t)
                (when (redirect-entry-written? t)
                  (path-write-text (redirect-entry-target t) "")
                ) ;when
              ) ;lambda
              targets
            ) ;for-each
            ;; record 实例直接共享：note-redirect-target! 就地修改字段，
            ;; 与原点对 set-cdr! 同为就地修改；唯一调用点不复用 targets，
            ;; 无需像原 map 转存那样隔离。
            (set! %redirect-frames (cons targets %redirect-frames))
          ) ;lambda
          thunk
          (lambda () (set! %redirect-frames saved))
        ) ;dynamic-wind
      ) ;let
    ) ;define

    ;; 目标在当前作用域内是否已落盘（只看声明它的最内层帧）。
    (define (redirect-target-written? target)
      (let loop
        ((frames %redirect-frames))
        (and (pair? frames)
          (let ((entry
                  (find (lambda (e) (equal? (redirect-entry-target e) target)) (car frames))
                ) ;entry
               ) ;
            (if entry (redirect-entry-written? entry) (loop (cdr frames)))
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    ;; 登记目标已落盘（同样只标记声明它的最内层帧）。
    (define (note-redirect-target! target)
      (let loop
        ((frames %redirect-frames))
        (when (pair? frames)
          (let ((entry
                  (find (lambda (e) (equal? (redirect-entry-target e) target)) (car frames))
                ) ;entry
               ) ;
            (if entry (redirect-entry-written?-set! entry #t) (loop (cdr frames)))
          ) ;let
        ) ;when
      ) ;let
    ) ;define

    (define (note-opts-targets! opts)
      (for-each note-redirect-target! (opts-file-targets opts))
    ) ;define

    ;; opts 中当前作用域已落盘的文件目标改追加模式（共享 fd 语义）。
    ;; 其余选项原样透传，不做合并或剔除；逐对 append 保序累加，末尾直接返回
    ;; acc（若再 reverse 会把 key/value 倒位，产出底层认不出的坏 plist）。
    (define (opts-append-written opts)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((and (opts-mode-key (car rem))
            (string? (cadr rem))
            (redirect-target-written? (cadr rem))
          ) ;and
          (loop (cddr rem)
            (append acc (list (car rem) (cadr rem) (opts-mode-key (car rem)) 'append))
          ) ;loop
         ) ;
         (else
           (loop (cddr rem) (append acc (list (car rem) (cadr rem))))
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 子进程派生前按作用域调整流选项，并登记本次实际落盘的目标。
    (define (scope-stream-opts opts)
      (let ((adjusted (opts-append-written opts)))
        (note-opts-targets! adjusted)
        adjusted
      ) ;let
    ) ;define

    ;; 内建命令只有 :stdout 会真正打开文件（且仅在没有共享输出端口时）；
    ;; 内建错误信息直接写 *stderr*，不经 :stderr 重定向，故不登记 stderr 目标。
    (define (builtin-scope-opts opts)
      (if (current-builtin-output-port)
        opts
        (let ((adjusted (opts-append-written opts)))
          (let ((out (opts-ref adjusted :stdout)))
            (when (string? out)
              (note-redirect-target! out)
            ) ;when
          ) ;let
          adjusted
        ) ;let
      ) ;if
    ) ;define

    ;; 未显式指定的流补 'inherit，对齐 run 的缺省（run 重建 opts 时会给未指定
    ;; 的 stdout/stderr 补 'inherit；%run-values 的缺省是 'capture，直接换用会
    ;; 把另一路输出吞掉）。
    (define (inherit-unspecified-streams opts)
      (append opts
        (if (opts-has? opts :stdout) '() (list :stdout 'inherit))
        (if (opts-has? opts :stderr) '() (list :stderr 'inherit))
      ) ;append
    ) ;define

    ;; opts 里指向文件的流目标（符号目标如 'stdout/'discard/'tee 不落盘）。
    (define (opts-file-targets opts)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((and (opts-mode-key (car rem)) (string? (cadr rem)))
          (loop (cddr rem) (cons (cadr rem) acc))
         ) ;
         (else (loop (cddr rem) acc))
        ) ;cond
      ) ;let
    ) ;define

    ;; 把 opts 里指向文件的流选项改为追加模式。
    ;; 管道各级依次独立派生，bash 里整条管道共享同一个已打开的 fd；
    ;; 若每级都按 2> 的截断模式打开同一文件，后一级会抹掉前一级的 stderr。
    (define (opts-force-append opts)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((and (opts-mode-key (car rem)) (string? (cadr rem)))
          (loop (cddr rem)
            (append acc (list (car rem) (cadr rem) (opts-mode-key (car rem)) 'append))
          ) ;loop
         ) ;
         ((opts-mode-key (car rem)) (loop (cddr rem) acc))
         (else
           (loop (cddr rem) (append acc (list (car rem) (cadr rem))))
         ) ;else
        ) ;cond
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
      (let ((cmd (unwrap-redirects c)) (redir-opts (pipe-member-redirect-opts c)))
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
              (expand-arg-list (cdr cmd))
            ) ;cons
            redir-opts
          ) ;cons
         ) ;
         (else (error 'value-error "gfsh: 管道成员不支持组合子包裹" cmd))
        ) ;cond
      ) ;let
    ) ;define

    ;; command 也列入本表：管道成员与后台任务需整节点序列化后交给 gf sh
    ;; 子进程（见 pipe-member->stage / eval-bg），不能直接当外部命令派生。
    (define (sh-special-form? sym)
      (memq sym
        '(sh-and sh-or sh-seq sh-not sh-if sh-pipe sh-bg sh-set sh-for sh-out
           sh-append sh-err sh-in sh-group gfsh env noop command)
      ) ;memq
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
          (append (redirect-opts (car stem) (cadr stem)) opts)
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

    ;; 单条重定向折算为底层 I/O opts，eval-redirect 与管道成员共用同一套
    ;; 映射（> >> 2> 2>&1 < <<），保证两处语义一致。
    (define (redirect-opts op raw-target)
      (let* ((expanded (expand-redirect-target raw-target))
             (target (if (null-device-target? expanded) 'discard expanded))
            ) ;
        ;; Windows 上 MSYS 风格路径（/c/... /tmp/...）交给 Windows API
        ;; 会出错或误落到 cwd 下相对路径（如 ./c/...），在重定向里
        ;; 会误建垃圾目录。此处统一拦截报错，提示用户改用 Windows 风格。
        ;; 'discard（/dev/null 映射）、'stdout、heredoc 等非字符串目标不受影响。
        (when (sh-msys-drive-path? target)
          (error 'value-error
            (string-append "gfsh: redirect target does not support MSYS-style path: \""
              target
              "\"; please use Windows style, e.g. \""
              (sh-msys-suggest target)
              "\""
            ) ;string-append
          ) ;error
        ) ;when
        (case op
          ;; 模式显式写出（而非依赖底层缺省），使同 fd 覆盖时能整组替换。
          ((sh-out) (append (stream-opt :stdout target) (list :stdout-mode 'truncate)))
          ((sh-append) (append (stream-opt :stdout target) (list :stdout-mode 'append)))
          ((sh-err)
           (if (or (eq? target 'stdout) (equal? target ''stdout))
             (list :stderr 'stdout)
             (append (stream-opt :stderr target) (list :stderr-mode 'truncate))
           ) ;if
          ) ;
          ((sh-in)
           (if (and (pair? target) (eq? (car target) 'sh-heredoc))
             (list :input (cadr target))
             (stream-opt :stdin target)
           ) ;if
          ) ;
        ) ;case
      ) ;let*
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
             (own-opts (redirect-opts op (car args)))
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
         ((gf) (eval-simple-command 'gf args opts))
         ((env) (eval-env-command args opts))
         (else (eval-simple-command op args opts))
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
