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
    (srfi srfi-13)
    (liii os)
    (liii path)
    (liii string)
  ) ;import
  (export sh-error-display eval-cd eval-echo eval-type eval-builtin-with-opts)
  (begin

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
      (let ((target (if (null? args) (getenv "HOME") (car args))))
        (cond ((not target) (sh-error-display "gfsh: cd: HOME 环境变量未设置") 1)
              ((not (string? target))
               (sh-error-display "gfsh: cd: 目标路径必须是字符串")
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

    ;; 内建命令的重定向：按 opts 中的 :stdout 改绑输出流求值，
    ;; 否则 echo hi > f 会静默丢弃重定向、数据不落盘却返回成功。
    ;; 支持文件目标（含 :stdout-mode 'append）与 'discard。
    (define (eval-builtin-with-opts thunk opts)
      (let ((out (opts-ref opts :stdout)) (mode (opts-ref opts :stdout-mode)))
        (cond ((not out) (thunk))
              ((eq? out 'discard)
               (let ((code 0))
                 (with-output-to-string (lambda () (set! code (thunk))))
                 code
               ) ;let
              ) ;
              ((string? out)
               ;; 先捕获到字符串再一次性写盘：s7 的 open-output-file
               ;; 不支持 append 参数，追加模式走 path-append-text。
               (let* ((code 0) (text (with-output-to-string (lambda () (set! code (thunk))))))
                 (if (eq? mode 'append) (path-append-text out text) (path-write-text out text))
                 code
               ) ;let*
              ) ;
              (else (sh-error-display "gfsh: 内建命令不支持该重定向目标") 1)
        ) ;cond
      ) ;let
    ) ;define

    (define *type-keywords*
      '("if" "then" "else" "elif" "fi" "case" "esac" "for" "select" "while"
        "until" "do" "done" "in" "function" "time" "{" "}" "!" "[[" "]]")
    ) ;define

    (define *type-builtins*
      '("cd" "echo" "type" "true" "false" "noop" "exit" "export")
    ) ;define

    (define (type-keyword? name)
      (and (member name *type-keywords*) #t)
    ) ;define

    (define (type-builtin? name)
      (and (member name *type-builtins*) #t)
    ) ;define

    (define (path-with-dir? name)
      (or (string-contains? name "/")
        (and (os-windows?)
          (or (string-contains? name "\\")
            (and (> (string-length name) 1) (char=? (string-ref name 1) #\:))
          ) ;or
        ) ;and
      ) ;or
    ) ;define

    (define (join-dir-file dir file)
      (let ((len (string-length dir)))
        (cond ((= len 0) file)
              ((memv (string-ref dir (- len 1)) '(#\/ #\\)) (string-append dir file))
              (else (string-append dir (if (os-windows?) "\\" "/") file))
        ) ;cond
      ) ;let
    ) ;define

    (define (windows-pathext-list)
      (let ((raw (getenv "PATHEXT")))
        (if (and raw (not (string-null? raw)))
          (map string-downcase (string-split raw #\;))
          '(".com" ".exe" ".bat" ".cmd")
        ) ;if
      ) ;let
    ) ;define

    (define (file-executable? p)
      (guard (e (#t #f))
        (and (not (isdir p))
          (if (os-windows?)
            (let* ((lower (string-downcase p)) (dot (string-index-right lower #\.)))
              (and (access p 'F_OK)
                dot
                (member (substring lower dot (string-length lower)) (windows-pathext-list))
                #t
              ) ;and
            ) ;let*
            (access p 'X_OK)
          ) ;if
        ) ;and
      ) ;guard
    ) ;define

    (define (name->candidates name)
      (if (not (os-windows?))
        (list name)
        (let* ((lower (string-downcase name))
               (dot (string-index-right lower #\.))
               (ext (and dot (substring lower dot (string-length lower))))
               (exts (windows-pathext-list))
              ) ;
          (if (and ext (member ext exts))
            (list name)
            (map (lambda (e) (string-append name e)) exts)
          ) ;if
        ) ;let*
      ) ;if
    ) ;define

    (define (find-direct-executable name)
      (let loop
        ((rem (name->candidates name)))
        (and (not (null? rem))
          (if (file-executable? (car rem)) (car rem) (loop (cdr rem)))
        ) ;and
      ) ;let
    ) ;define

    (define (get-path-dirs)
      (let ((p (getenv "PATH")))
        (if (or (not p) (string-null? p))
          '()
          (map (lambda (d) (if (string-null? d) "." d)) (string-split p (pathsep)))
        ) ;if
      ) ;let
    ) ;define

    (define (find-dir-executables dir candidates all?)
      (let loop
        ((rem candidates) (acc '()))
        (if (null? rem)
          (reverse acc)
          (let ((full (join-dir-file dir (car rem))))
            (if (file-executable? full)
              (if (not all?) (list full) (loop (cdr rem) (cons full acc)))
              (loop (cdr rem) acc)
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (find-executables-in-path name all?)
      (let ((cands (name->candidates name)))
        (let loop
          ((rem (get-path-dirs)) (acc '()))
          (cond ((null? rem) (reverse acc))
                (else
                  (let ((found (find-dir-executables (car rem) cands all?)))
                    (cond ((null? found) (loop (cdr rem) acc))
                          ((not all?) found)
                          (else (loop (cdr rem) (append (reverse found) acc)))
                    ) ;cond
                  ) ;let
                ) ;else
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (type-lookup-one name mode all?)
      (cond
       ((path-with-dir? name)
        (let ((p (find-direct-executable name)))
          (if p (list (cons 'file p)) '())
        ) ;let
       ) ;
       ((eq? mode 'force-path)
        (map (lambda (p) (cons 'file p)) (find-executables-in-path name all?))
       ) ;
       (else
         (let* ((kw (and (type-keyword? name) (list (cons 'keyword name))))
                (bt (and (type-builtin? name) (list (cons 'builtin name))))
               ) ;
           (cond ((and (not all?) kw) kw)
                 ((and (not all?) bt) bt)
                 (else
                   (let* ((matches (append (or kw '()) (or bt '())))
                          (need-files? (or all? (null? matches)))
                          (files (if need-files? (find-executables-in-path name all?) '()))
                         ) ;
                     (append matches (map (lambda (p) (cons 'file p)) files))
                   ) ;let*
                 ) ;else
           ) ;cond
         ) ;let*
       ) ;else
      ) ;cond
    ) ;define

    (define (type-output-match name kind val mode)
      (case mode
       ((normal)
        (display
          (string-append name
            " is "
            (case kind
             ((keyword) "a shell keyword\n")
             ((builtin) "a shell builtin\n")
             ((file) (string-append val "\n"))
            ) ;case
          ) ;string-append
        ) ;display
       ) ;
       ((type) (display kind) (newline))
       ((path force-path) (when (eq? kind 'file) (display val) (newline)))
      ) ;case
    ) ;define

    (define (type-parse-flags flag-str cur-mode cur-all?)
      (let ((len (string-length flag-str)))
        (let loop
          ((i 1) (m cur-mode) (a cur-all?))
          (if (= i len)
            (values #t m a #f)
            (case (string-ref flag-str i)
                  ((#\a) (loop (+ i 1) m #t))
                  ((#\f) (loop (+ i 1) m a))
                  ((#\t) (loop (+ i 1) 'type a))
                  ((#\p) (loop (+ i 1) 'path a))
                  ((#\P) (loop (+ i 1) 'force-path a))
                  (else (values #f m a (string-ref flag-str i)))
            ) ;case
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (type-parse-args args)
      (let loop
        ((rem args) (mode 'normal) (all? #f) (names '()))
        (cond ((null? rem) (values 0 mode all? (reverse names)))
              ((not (string? (car rem)))
               (sh-error-display "gfsh: type: 参数必须是字符串")
               (values 1 mode all? '())
              ) ;
              ((string=? (car rem) "--help")
               (display "type: type [-afptP] name [name ...]\nDisplay information about command type.\n\nFor each NAME, indicate how it would be interpreted if used as a command name.\n\nOptions:\n  -a  display all locations containing an executable named NAME\n  -f  suppress shell function lookup\n  -p  return the name of the disk file that would be executed, or nothing if `type -t NAME' would not return 'file'\n  -P  force a PATH search for each NAME, even if it is a builtin\n  -t  output a single word: alias, keyword, function, builtin, file\n\nArguments:\n  NAME  Command name to be interpreted.\n\nExit Status:\n  Returns success if all of the NAMEs are found; fails if any are not found.\n"
               ) ;display
               (values 0 'help all? '())
              ) ;
              ((string=? (car rem) "--")
               (values 0 mode all? (append (reverse names) (cdr rem)))
              ) ;
              ((and (null? names)
                 (> (string-length (car rem)) 1)
                 (char=? (string-ref (car rem) 0) #\-)
               ) ;and
               (let-values (((ok? next-m next-a bad-char) (type-parse-flags (car rem) mode all?)))
                 (if ok?
                   (loop (cdr rem) next-m next-a names)
                   (begin
                     (sh-error-display (string-append "gfsh: type: -"
                                         (string bad-char)
                                         ": invalid option\ntype: usage: type [-afptP] [name ...]"
                                       ) ;string-append
                     ) ;sh-error-display
                     (values 2 mode all? '())
                   ) ;begin
                 ) ;if
               ) ;let-values
              ) ;
              (else (loop (cdr rem) mode all? (cons (car rem) names)))
        ) ;cond
      ) ;let
    ) ;define

    (define (eval-type-one name mode all?)
      (let ((matches (type-lookup-one name mode all?)))
        (if (null? matches)
          (begin
            (when (eq? mode 'normal)
              (sh-error-display (string-append "gfsh: type: " name ": not found"))
            ) ;when
            1
          ) ;begin
          (begin
            (for-each (lambda (m) (type-output-match name (car m) (cdr m) mode)) matches)
            0
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

    (define (eval-type args)
      (let-values (((status mode all? names) (type-parse-args args)))
        (if (not (= status 0))
          status
          (let loop
            ((rem names) (exit-code 0))
            (if (null? rem)
              exit-code
              (let ((code (eval-type-one (car rem) mode all?)))
                (loop (cdr rem) (if (= code 0) exit-code 1))
              ) ;let
            ) ;if
          ) ;let
        ) ;if
      ) ;let-values
    ) ;define

  ) ;begin
) ;define-library
