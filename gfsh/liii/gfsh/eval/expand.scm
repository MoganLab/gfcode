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

;; 命令替换与参数展开：从 eval.scm 抽出的展开簇。
;;
;; 破环关键（环 2：展开 → 求值）：导出函数带 ev 回调参数，ev 必须是公开的
;; sh-stem-eval，不能误传 sh-stem-eval-with-opts——命令替换里的嵌套命令
;; 也要走完整求值流程（含顶层边界处理）。

(define-library (liii gfsh eval expand)
  (import (scheme base)
    (scheme char)
    (scheme write)
    (liii string)
    (liii subprocess)
    (liii either)
    (liii gfsh state)
    (liii gfsh resolve)
    (liii gfsh builtin command)
    (liii gfsh builtin)
    (liii gfsh opts)
    (liii gfsh eval redirect)
  ) ;import
  (export eval-cmd-for-output expand-arg-list)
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
    ;; 子进程捕获 stdout）；查询/帮助/无命令名/无效选项整体
    ;; 在本进程求值（command-parse-args 是纯函数，不会重复输出）。
    (define (eval-command-for-output cmd ev)
      (let-values (((status mode p? names message) (command-parse-args (cdr cmd))))
        (cond ((not (= status 0)) (sh-error-display message) "")
              ((and (eq? mode 'exec) (pair? names))
               (let ((expanded (expand-arg-list names ev)))
                 (if (null? expanded)
                   ""
                   (let ((head-name (car expanded)) (rest (cdr expanded)))
                     (eval-cmd-for-output (cons (or (command-standard-head head-name p?) (string->symbol head-name)) rest)
                       ev
                     ) ;eval-cmd-for-output
                   ) ;let
                 ) ;if
               ) ;let
              ) ;
              (else (with-output-to-string (lambda () (ev cmd))))
        ) ;cond
      ) ;let-values
    ) ;define

    (define (capture-external cmd ev opts)
      (let* ((head (if (pair? cmd) (car cmd) cmd))
             (args (if (pair? cmd) (expand-arg-list (cdr cmd) ev) '()))
             (full-cmd (cons (sh-resolve-command-head (head->string head)) args))
             (res (apply run-either full-cmd :stdout 'capture :timeout (default-timeout) opts)
             ) ;res
            ) ;
        (if (either-right? res)
          (to-right res)
          (let ((err (to-left res)))
            (display (process-error-stderr err) *stderr*)
            (process-error-stdout err)
          ) ;let
        ) ;if
      ) ;let*
    ) ;define

    (define (eval-cmd-for-output cmd ev)
      (let* ((input? (and (redirect-node? cmd) (eq? (car cmd) 'sh-in)))
             (opts
               (if input?
                 (redirect-opts 'sh-in (cadr cmd) (lambda (c) (eval-cmd-for-output c ev)))
                 '()
               ) ;if
             ) ;opts
             (cmd (if input? (caddr cmd) cmd))
            ) ;
        ;; bash 语义：命令替换结果剔除尾部换行（含 Windows 的 \r\n）
        (string-trim-right
          (cond
           ((and (pair? cmd) (eq? (car cmd) 'command)) (eval-command-for-output cmd ev))
           ((or (eq? cmd 'rm)
              (and (pair? cmd) (memq (car cmd) '(rm cd echo type true false noop
                                                  exit)))
            ) ;or
            (with-output-to-string (lambda () (ev cmd)))
           ) ;
           (else (capture-external cmd ev opts))
          ) ;cond
          (lambda (c) (memv c '(#\return #\newline)))
        ) ;string-trim-right
      ) ;let*
    ) ;define

    (define (eval-and-split-output cmd ev)
      (tokenize-output (eval-cmd-for-output cmd ev))
    ) ;define

    (define (expand-arg-list args ev)
      (let loop
        ((rem args) (acc '()))
        (if (null? rem)
          (reverse acc)
          (let ((arg (car rem)))
            (if (and (pair? arg) (eq? (car arg) 'sh-cmd))
              (let ((words (eval-and-split-output (cadr arg) ev)))
                (loop (cdr rem) (append (reverse words) acc))
              ) ;let
              (loop (cdr rem)
                (cons (sh-expand-arg arg (lambda (c) (eval-cmd-for-output c ev))) acc)
              ) ;loop
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
