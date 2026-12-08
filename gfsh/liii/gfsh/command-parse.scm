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

;; command 内建的参数解析与命令头解析（零依赖叶子模块）。
;;
;; 从 (liii gfsh command) 拆出的纯解析/查找簇：command-parse-args 与
;; command-standard-head 等被 (liii gfsh expand) 的命令替换用到，若留在
;; command（依赖 expand）会形成 expand ↔ command 环。故独立成无内部依赖的
;; 叶子库，供 expand 与 command 同时依赖。

(define-library (liii gfsh command-parse)
  (import (scheme base)
    (scheme char)
    (scheme write)
    (liii os)
    (liii string)
    (liii gfsh lookup)
  ) ;import
  (export command-parse-args command-standard-path-executable
    command-standard-head command-not-found?
  ) ;export
  (begin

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

    (define *command-usage* "command: usage: command [-pVv] command [arg ...]")

    (define *command-help*
      (string-append "command: command [-pVv] command [arg ...]\n"
        "    Execute a simple command or display information about commands.\n"
        "\n"
        "    Runs COMMAND with ARGS suppressing shell function lookup, or display\n"
        "    information about the specified COMMANDs.\n" "\n" "    Options:\n"
        "      -p    use a default value for PATH that is guaranteed to find all of\n"
        "            the standard utilities\n"
        "      -v    print a description of COMMAND similar to the `type' builtin\n"
        "      -V    print a more verbose description of each COMMAND\n" "\n"
        "    Exit Status:\n"
        "    Returns exit status of COMMAND, or failure if COMMAND is not found.\n"
      ) ;string-append
    ) ;define

    ;; 选项参数：至少两个字符且以 - 开头（单个 `-` 视为命令名）。
    (define (command-option-arg? arg)
      (and (string? arg) (> (string-length arg) 1) (char=? (string-ref arg 0) #\-))
    ) ;define

    ;; 解析合并短选项（如 -pv / -Vp）：返回 (values ok? mode p? bad-char)。
    ;; 同一选项重复出现时以最后一次为准。
    (define (command-parse-flags flag-str cur-mode cur-p?)
      (let ((len (string-length flag-str)))
        (let loop
          ((i 1) (m cur-mode) (p cur-p?))
          (if (= i len)
            (values #t m p #f)
            (case (string-ref flag-str i)
                  ((#\p) (loop (+ i 1) m #t))
                  ((#\v) (loop (+ i 1) 'v p))
                  ((#\V) (loop (+ i 1) 'V p))
                  (else (values #f m p (string-ref flag-str i)))
            ) ;case
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (command-invalid-option-message bad-char)
      (string-append "gfsh: command: -"
        (string bad-char)
        ": invalid option\n"
        *command-usage*
      ) ;string-append
    ) ;define

    ;; 解析 command 的参数（纯函数：不展开、不产生任何输出），
    ;; 返回 (values status mode p? names message)：
    ;;   status  0 正常 / 2 无效选项
    ;;   mode    'exec 执行 / 'v 简述 / 'V 详述 / 'help 打印帮助
    ;;   p?      是否启用标准 PATH 兜底
    ;;   names   选项之后的命令名与参数（原样保留，可含未展开的展开节点）
    ;;   message 需由调用方输出的文本：无效选项为 stderr 报错（status 2），
    ;;           'help 为 stdout 帮助，其余为 #f
    ;; 非字符串参数一律当作命令名/参数（展开节点由调用方负责展开）。
    (define (command-parse-args args)
      (let loop
        ((rem args) (mode 'exec) (p? #f) (names '()))
        (cond ((null? rem) (values 0 mode p? (reverse names) #f))
              ((and (null? names) (string? (car rem)) (string=? (car rem) "--help"))
               (values 0 'help p? '() *command-help*)
              ) ;
              ((and (null? names) (string? (car rem)) (string=? (car rem) "--"))
               (values 0 mode p? (cdr rem) #f)
              ) ;
              ((and (null? names) (command-option-arg? (car rem)))
               (let-values (((ok? next-m next-p bad-char) (command-parse-flags (car rem) mode p?)))
                 (if ok?
                   (loop (cdr rem) next-m next-p names)
                   (values 2 mode p? '() (command-invalid-option-message bad-char))
                 ) ;if
               ) ;let-values
              ) ;
              (else (loop (cdr rem) mode p? (cons (car rem) names)))
        ) ;cond
      ) ;let
    ) ;define

    ;; -p 用的平台标准 PATH（不改动宿主 PATH，仅在当前 PATH 落空时兜底）。
    (define (command-standard-path)
      (if (os-windows?)
        (let ((root (or (getenv "SystemRoot") (getenv "WINDIR") "C:\\Windows")))
          (string-append root "\\system32;" root ";" root "\\System32\\Wbem")
        ) ;let
        "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
      ) ;if
    ) ;define

    ;; 在标准 PATH 中查找裸名可执行文件：命中返回绝对路径，落空返回 #f。
    ;; 含路径分隔符的名字不做查找（尊重调用者显式指定的路径）。
    (define (command-standard-path-executable name)
      (and (string? name)
        (not (path-with-dir? name))
        (let loop
          ((dirs (string-split (command-standard-path) (pathsep))))
          (and (pair? dirs)
            (or
              (let ((found (find-dir-executables (car dirs) (name->candidates name) #f)))
                (and (pair? found) (car found))
              ) ;let
              (loop (cdr dirs))
            ) ;or
          ) ;and
        ) ;let
      ) ;and
    ) ;define

  ) ;begin
) ;define-library
