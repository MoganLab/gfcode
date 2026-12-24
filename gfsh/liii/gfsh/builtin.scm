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

(define-library (liii gfsh builtin)
  (import (scheme base)
    (scheme write)
    (scheme char)
    (scheme file)
    (srfi srfi-13)
    (liii os)
    (liii path)
    (liii string)
    (liii gfsh state)
  ) ;import
  (export sh-error-display eval-cd eval-echo eval-builtin-with-opts
    current-builtin-output-port
  ) ;export
  (begin

    ;; 复合命令重定向期间共享已打开端口，避免每条内建命令重复截断文件。
    (define current-builtin-output-port (make-parameter #f))

    ;; 错误信息统一写 s7 内建的 *stderr* 而非 (current-error-port)：
    ;; Windows 下 gf 宿主对后者有兼容问题，脚本向其写入后未显式 exit 时
    ;; 进程退出码会变成 127，导致测试运行器误判失败。
    (define (sh-error-display msg)
      (display msg *stderr*)
      (newline *stderr*)
    ) ;define

    ;; cd 失败（目录不存在、无权限等）时 chdir 会抛错而非返回 #f，
    ;; 这里统一捕获并转为退出码 1，向 stderr 输出可读信息，
    ;; 保证 sh-or / sh-if 等组合子的兜底分支可达。
    (define (eval-cd args)
      ;; 无参 cd 回 home：经 sh-home-dir 按平台取值
      ;; （Windows 无 HOME，取 USERPROFILE），与波浪号展开一致。
      (let ((target (if (null? args) (sh-home-dir) (car args))))
        (cond ((not target)
               (sh-error-display "gfsh: cd: home 环境变量未设置（HOME/USERPROFILE）")
               1
              ) ;
              ((not (string? target))
               (sh-error-display "gfsh: cd: 目标路径必须是字符串")
               1
              ) ;
              ((sh-msys-drive-path? target)
               (sh-error-display (sh-msys-error-message "cd" target))
               (let ((mapped (sh-msys-mapped-path target)))
                 (when mapped
                   (display "please use the rewritten command:\n" *stderr*)
                   (display "cd " *stderr*)
                   (display (string-replace mapped "\\" "/") *stderr*)
                   (newline *stderr*)
                 ) ;when
               ) ;let
               1
              ) ;
              (else
                (guard
                  (e
                   (#t
                     (sh-error-display (string-append "gfsh: cd: "
                                         (if (error-object? e) (error-object-message e) "切换目录失败")
                                       ) ;string-append
                     ) ;sh-error-display
                     1
                   ) ;
                  ) ;e
                  (chdir target)
                  0
                ) ;guard
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 内建 echo：支持 -n（抑制换行）与 -e（解释转义），可合并（-ne）。
    ;; LLM 生成 echo -n / echo -e 极常见，不支持会把选项当正文输出。
    (define (echo-flag? str)
      (and (string? str)
        (> (string-length str) 1)
        (char=? (string-ref str 0) #\-)
        (let loop
          ((i 1))
          (or (= i (string-length str))
            (and (memv (string-ref str i) '(#\n #\e)) (loop (+ i 1)))
          ) ;or
        ) ;let
      ) ;and
    ) ;define

    (define (echo-parse-flags args)
      (let loop
        ((rem args) (newline? #t) (escape? #f))
        (if (and (not (null? rem)) (echo-flag? (car rem)))
          (let ((flag (car rem)))
            (loop (cdr rem)
              (and newline? (not (string-contains? flag "n")))
              (or escape? (string-contains? flag "e"))
            ) ;loop
          ) ;let
          (values rem newline? escape?)
        ) ;if
      ) ;let
    ) ;define

    (define (echo-unescape str)
      (let ((len (string-length str)))
        (let loop
          ((i 0) (acc '()))
          (if (>= i len)
            (apply string-append (reverse acc))
            (let ((c (string-ref str i)))
              (if (and (char=? c #\\) (< (+ i 1) len))
                (let ((n (string-ref str (+ i 1))))
                  (loop (+ i 2)
                    ;; s7 仅认 \n \t \r \\ 等少数转义，
                    ;; 响铃/退格等用 integer->char 构造
                    (cons
                      (case n
                       ((#\n) "\n")
                       ((#\t) "\t")
                       ((#\r) "\r")
                       ((#\\) "\\")
                       ((#\a) (string (integer->char 7)))
                       ((#\b) (string (integer->char 8)))
                       ((#\f) (string (integer->char 12)))
                       ((#\v) (string (integer->char 11)))
                       (else (string #\\ n))
                      ) ;case
                      acc
                    ) ;cons
                  ) ;loop
                ) ;let
                (loop (+ i 1) (cons (string c) acc))
              ) ;if
            ) ;let
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (eval-echo args)
      (let-values (((rest newline? escape?) (echo-parse-flags args)))
        (let ((text (string-join rest " ")))
          (display (if escape? (echo-unescape text) text))
          (if newline? (newline))
          0
        ) ;let
      ) ;let-values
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

    ;; 在整个内建求值期间共享端口，保证命令分组中多条 echo 依次写入，
    ;; 不会像每条命令独立 path-write-text 那样反复截断同一文件。
    (define (eval-builtin-with-port port thunk)
      (let ((original (current-output-port)))
        (dynamic-wind (lambda () (set! (current-output-port) port))
          thunk
          (lambda () (set! (current-output-port) original) (close-output-port port))
        ) ;dynamic-wind
      ) ;let
    ) ;define

    ;; 内建命令的重定向：按 opts 中的 :stdout 改绑输出流求值，
    ;; 支持文件目标（含 :stdout-mode 'append）与 'discard。
    (define (eval-builtin-with-opts thunk opts)
      (let ((out (opts-ref opts :stdout)) (mode (opts-ref opts :stdout-mode)))
        (cond
         ((current-builtin-output-port)
          (let ((original (current-output-port)))
            (dynamic-wind (lambda () (set! (current-output-port) (current-builtin-output-port)))
              thunk
              (lambda () (set! (current-output-port) original))
            ) ;dynamic-wind
          ) ;let
         ) ;
         ((not out) (thunk))
         ((eq? out 'discard)
          (let ((code 0))
            (with-output-to-string (lambda () (set! code (thunk))))
            code
          ) ;let
         ) ;
         ((string? out)
          (eval-builtin-with-port (open-output-file out (if (eq? mode 'append) "a" "w"))
            thunk
          ) ;eval-builtin-with-port
         ) ;
         (else (sh-error-display "gfsh: 内建命令不支持该重定向目标") 1)
        ) ;cond
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
