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

;; gfsh `command` 内建命令实现：bash `command [-pVv] name [arg ...]` 子集。
;;
;; 语义要点（对照 bash 5.2 实测）：
;; - 执行模式（无 -v/-V）：剥掉 command 前缀后按内层命令正常分派。gfsh 没有
;;   shell 函数与别名，「抑制函数查找」天然成立；内建命令仍在当前 shell 生效
;;   （`command cd /` 保留 cwd 变更）。
;; - 查询模式 -v：打印命令名（内建/关键字）或可执行文件路径，找不到静默；
;;   -V：打印 `name is ...` 详述，找不到向 stderr 报 not found。
;;   两者都复用 (liii gfsh builtin type) 的分类与 PATH 查找，不重复实现。
;; - 选项只在第一个命令名之前识别（`command ls -v` 的 -v 属于 ls）；
;;   `--` 结束选项；`--help` 打印用法。
;; - -p：bash 用编译期默认 PATH 保证找到标准工具；gfsh 无编译期 PATH，改为
;;   「当前 PATH 落空时用平台标准 PATH 兜底」，不改动宿主环境变量。
;; - 退出码：执行模式返回内层命令退出码（找不到 127）；无命令名 0；
;;   无效选项 2；查询模式多名字时只要有一个能找到即 0，全部找不到才 1
;;   （bash 5.2 实测语义，找不到的名字静默跳过）。
;;
;; 安全：`command rm` 会绕过 sh-check-safety! 的「按节点头匹配」黑名单，
;; 故调用方（eval.scm）在剥掉前缀后必须对内层命令补做一次安全扫描。

(define-library (liii gfsh command)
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
    (liii gfsh lookup)
    (liii gfsh scoop)
    (liii gfsh builtin type)
    (liii gfsh resolve)
    (liii gfsh state)
    (liii gfsh exit)
    (liii gfsh opts)
    (liii gfsh expand)
    (liii gfsh redirect-scope)
    (liii gfsh command-parse)
  ) ;import
  (export command-standard-path-executable eval-command-query
    eval-simple-command eval-env-command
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

    ;; command 内建：查询模式（-v/-V）与 --help 在本进程求值并遵循重定向；
    ;; 执行模式剥掉前缀后重新分派（内建仍在当前 shell 生效），并补做安全
    ;; 扫描，防止 `command rm` 绕过 sh-check-safety! 的按节点头黑名单。
    ;; ev 为公开的 sh-stem-eval，内含安全扫描。
    (define (eval-command args opts ev)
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
                      (eval-simple-command (string->symbol head-name) rest opts ev)
                    ) ;if
                  ) ;let
                ) ;let
              ) ;else
        ) ;cond
      ) ;let-values
    ) ;define

    ;; ev 为公开的 sh-stem-eval，内含安全扫描；展开参数时作为回调传入。
    (define (eval-simple-command cmd-sym args opts ev)
      (let ((expanded-args (expand-arg-list args ev)))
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
         ((command) (eval-command expanded-args opts ev))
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
    ;; 赋值值先展开（FOO=$BAR），再收集到 :env。ev 为公开 sh-stem-eval。
    (define (eval-env-command args opts ev)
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
            (if assign
              (loop (cdr rem) (cons assign envs))
              (let ((cmd-sym (string->symbol expanded))
                    (sub-args (cdr rem))
                    (opts2
                      (if (null? envs) opts (append opts (list :env (reverse envs))))
                    ) ;opts2
                   ) ;
                (eval-simple-command cmd-sym sub-args opts2 ev)
              ) ;let
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    ;; 取 `type -t` 的单词输出（keyword/builtin/file），找不到返回 #f。
    ;; -t 模式对未找到的命令保持静默，故可安全用于存在性判定。
    ;; 一律用 `--` 终止 type 自身的选项解析：待查名字可能形如 -v
    ;; （`command -v ls -v`），否则会被 type 当成自己的选项而报错。
    (define (command-type-kind name)
      (let ((out (with-output-to-string (lambda () (eval-type (list "-t" "--" name))))))
        (if (string-null? out) #f (string-trim-right out char-whitespace?))
      ) ;let
    ) ;define

    ;; 取 `type -p` 的路径输出（仅在 kind 为 file 时调用）。
    (define (command-type-path name)
      (string-trim-right
        (with-output-to-string (lambda () (eval-type (list "-p" "--" name))))
        char-whitespace?
      ) ;string-trim-right
    ) ;define

    ;; 描述单个命令名，返回是否找到。-p 兜底命中时按 file 处理。
    (define (command-describe-one name mode p?)
      (let* ((kind (command-type-kind name))
             (std (and (not kind) p? (command-standard-path-executable name)))
             (kind (or kind (and std "file")))
            ) ;
        (if (not kind)
          (begin
            (when (eq? mode 'V)
              (sh-error-display (string-append "gfsh: command: " name ": not found"))
              (let ((hint (sh-scoop-hint name)))
                (when hint
                  (sh-error-display hint)
                ) ;when
              ) ;let
            ) ;when
            #f
          ) ;begin
          (begin
            (case mode
             ((v)
              (display (if (string=? kind "file") (or std (command-type-path name)) name))
              (newline)
             ) ;
             (else
               (if std
                 (begin
                   (display (string-append name " is " std))
                   (newline)
                 ) ;begin
                 (eval-type (list "--" name))
               ) ;if
             ) ;else
            ) ;case
            #t
          ) ;begin
        ) ;if
      ) ;let*
    ) ;define

    ;; 查询模式（-v/-V）入口：names 须为已展开的字符串列表。
    ;; 无命令名时返回 0（对齐 bash）；多名字时只要有一个能找到即 0，
    ;; 全部找不到才 1（找不到的名字静默跳过，-V 另报 not found）。
    (define (eval-command-query names mode p?)
      (if (null? names)
        0
        (let loop
          ((rem names) (found? #f))
          (if (null? rem)
            (if found? 0 1)
            (loop (cdr rem) (or (command-describe-one (car rem) mode p?) found?))
          ) ;if
        ) ;let
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
