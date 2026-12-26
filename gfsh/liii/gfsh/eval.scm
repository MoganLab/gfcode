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
    (liii gfsh builtin)
    (liii gfsh state)
    (liii gfsh resolve)
    (liii gfsh lookup)
    (liii gfsh builtin type)
    (liii gfsh eval command)
    (liii gfsh scoop)
    (liii gfsh exit)
    (liii gfsh opts)
    (liii gfsh eval expand)
    (liii gfsh redirect-scope)
    (liii gfsh eval redirect)
    (liii gfsh eval pipe)
    (liii gfsh eval job)
    (liii gfsh glob)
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
             (own-opts (redirect-opts op
                         (car args)
                         (lambda (cmd) (eval-cmd-for-output cmd sh-stem-eval))
                       ) ;redirect-opts
             ) ;own-opts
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
    ;;
    ;; 本函数是所有命令节点的唯一分派点，其返回值即为该命令的退出码。
    ;; 在此统一回写 $?（上一条命令退出码），覆盖简单命令/内建/外部命令/
    ;; 管道/重定向/if/for/and/or/not/赋值/后台等全部类型，与 bash 语义
    ;; 一致（所有被执行的命令都更新 $?）。
    (define (sh-stem-eval-with-opts stem opts)
      (unless (pair? stem)
        ;; 非 pair 输入是畸形 stem（字符串/数字等），静默返回成功
        ;; 会掩盖错误；明确报可读 value-error。
        (error 'value-error "gfsh: 非法 stem 节点（需为命令列表）" stem)
      ) ;unless
      (let ((op (car stem)) (args (cdr stem)))
        (let ((code
                ;; 命令头是展开节点（~/bin/tool 的 (sh-concat (sh-tilde) ...)、
                ;; $CMD 的 (sh-ref ...) 等）：case 的 list key 会按成员语义
                ;; 误匹配，先按 pair 分流。波浪号头展开后按外部命令派生
                ;; （与 bash 一致：带路径的词不走内建/PATH 查找）。
                (if (pair? op)
                  (eval-expanded-head op args opts)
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
                   ;; 赋值值先展开（issue #242：FOO=$BAR 存 sh-ref 节点，
                   ;; FOO=\$x 存字面字符串，统一经 sh-expand-arg 展开）。
                   ((sh-set)
                    (sh-var-set! (car args)
                      (sh-expand-arg (cadr args) (lambda (c) (eval-cmd-for-output c sh-stem-eval)))
                    ) ;sh-var-set!
                    0
                   ) ;
                   ((sh-for) (eval-for-loop (car args) (cdadr args) (caddr args) opts))
                   ;; while 循环解析阶段已产出 sh-while 节点（避免 guard 整条拦截），
                   ;; 但执行层不支持：在此明确告知用户，而非静默跳过或崩溃。
                   ((sh-while)
                    (error 'value-error
                      "gfsh: 'while' loop is not supported, please use 'for' loop syntax"
                    ) ;error
                   ) ;
                   ;; case 解析阶段已产出 sh-case 节点（避免 guard 整条拦截），
                   ;; 但执行层不支持：在此明确告知用户，而非静默跳过或崩溃。
                   ((sh-case)
                    (error 'value-error
                      "gfsh: 'case' syntax is not supported, please use 'if' syntax"
                    ) ;error
                   ) ;
                   ((sh-bg) (eval-bg (car args) opts sh-stem-eval))
                   ((sh-out sh-append sh-err sh-in) (eval-redirect op args opts))
                   ;; 外层重定向按 bash 作用于整条管道，先剥掉再交给 eval-pipe；
                   ;; :stdout 仍由 opts 携带（只决定末级输出去向）。
                   ((sh-pipe) (eval-pipe-node stem opts sh-stem-eval))
                   ;; gfsh：bash 子shell ( ... ) 的内部标记，在本进程求值并隔离 cwd；
                   ;; 脚本文件执行统一由外部 gf sh 子命令（run-gfsh-cli）负责。
                   ((gfsh) (eval-subshell args opts))
                   ;; gf 始终作为普通外部命令派生，不再有特殊形式语义。
                   ((gf) (eval-simple-command 'gf args opts sh-stem-eval))
                   ((env) (eval-env-command args opts sh-stem-eval))
                   (else (eval-simple-command op args opts sh-stem-eval))
                  ) ;case
                ) ;if
              ) ;code
             ) ;
          (sh-set-last-status! code)
          code
        ) ;let
      ) ;let
    ) ;define

    ;; 展开节点命令头：~/bin/tool 取 sh-expand-arg 展开（tilde → home）；
    ;; $CMD / $(...) 等其余动态头无法静态得知命令身份，明确报不支持，
    ;; 而非把模板占位符直接抛给用户（symbol->string 的 type-error）。
    (define (eval-expanded-head op args opts)
      (if (sh-tilde-head? op)
        (eval-external-command
          (cons (sh-expand-command-head op (lambda (c) (eval-cmd-for-output c sh-stem-eval)))
            (expand-arg-list args sh-stem-eval)
          ) ;cons
          opts
        ) ;eval-external-command
        (error 'value-error
          "gfsh: 动态命令名不支持（$VAR/$(...) 作为命令），请直接写出命令名或路径"
        ) ;error
      ) ;if
    ) ;define

    ;; 全树预检：发现 sh-glob 活动模式节点立即报错，避免任何命令在 glob
    ;; 被展开前先行执行产生副作用。遍历命令参数与所有组合子/重定向/分支/循环节点。
    (define (glob-free? x)
      (cond ((sh-glob? x) #f)
            ((string? x) #t)
            ((symbol? x) #t)
            ((and (pair? x) (pair? (car x))) (every glob-free? x))
            ((pair? x)
             (let ((op (car x)))
               (case op
                ((sh-ref sh-tilde sh-path) #t)
                ((sh-heredoc) (glob-free? (cadr x)))
                ((sh-glob) #f)
                ((sh-concat sh-list) (every glob-free? (cdr x)))
                ((sh-cmd sh-proc-in) (glob-free? (cadr x)))
                ((sh-out sh-append sh-err sh-in)
                 (and (glob-free? (cadr x)) (glob-free? (caddr x)))
                ) ;
                ((sh-for) (and (glob-free? (caddr x)) (glob-free? (cadddr x))))
                ((sh-set) (glob-free? (caddr x)))
                ((sh-bg) (glob-free? (cadr x)))
                ((sh-not) (glob-free? (cadr x)))
                ((sh-if)
                 (and (glob-free? (cadr x)) (glob-free? (caddr x)) (glob-free? (cadddr x)))
                ) ;
                ((sh-and sh-or sh-seq sh-pipe sh-group gfsh) (every glob-free? (cdr x)))
                ((sh-while sh-case) (every glob-free? (cdr x)))
                (else (every glob-free? (cdr x)))
               ) ;case
             ) ;let
            ) ;
            (else #t)
      ) ;cond
    ) ;define

    (define (assert-glob-free stem)
      (unless (glob-free? stem)
        (error 'value-error
          "gfsh: pathname expansion (globbing) is not supported; quote or escape the pattern to pass it literally"
        ) ;error
      ) ;unless
    ) ;define

    (define (sh-stem-eval stem)
      ;; 执行前预检整棵树，发现 glob 活动模式立即拒绝。
      (assert-glob-free stem)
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
