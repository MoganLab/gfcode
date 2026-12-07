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

;; gfsh `type` 内建命令实现：按 PATH（与内建/关键字）解析命令头，
;; Windows 上裸名 find 经 sh-lookup-find-path 解析为 GNU find。
;; 从 (liii gfsh builtin) 拆出，保持 builtin.scm 在行数上限内。

(define-library (liii gfsh type)
  (import (scheme base)
    (scheme char)
    (scheme write)
    (srfi srfi-1)
    (srfi srfi-13)
    (liii os)
    (liii string)
    (liii gfsh builtin)
    (liii gfsh resolve)
  ) ;import
  (export eval-type)
  (begin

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

    ;; Windows 上裸名 find 不走原生 PATH 搜索：用 sh-lookup-find-path
    ;; 解析到 scoop 安装的 GNU find，避免报告 System32 原生 find。
    ;; 命中返回单条 (file . <path>)；落空返回 '()，交 eval-type-one 报
    ;; "not found"。非 Windows 或非 find 返回 'fallthrough 表示继续
    ;; 原有 PATH 搜索逻辑。
    (define (find-resolution-match name)
      (cond ((not (sh-find-command-name? name)) 'fallthrough)
            (else
              (let ((resolved (sh-lookup-find-path)))
                (if resolved (list (cons 'file resolved)) '())
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (type-lookup-one name mode all?)
      (cond
       ((path-with-dir? name)
        (let ((p (find-direct-executable name)))
          (if p (list (cons 'file p)) '())
        ) ;let
       ) ;
       ((eq? mode 'force-path)
        (let ((fm (find-resolution-match name)))
          (if (eq? fm 'fallthrough)
            (map (lambda (p) (cons 'file p)) (find-executables-in-path name all?))
            fm
          ) ;if
        ) ;let
       ) ;
       (else
         (let* ((kw (and (type-keyword? name) (list (cons 'keyword name))))
                (bt (and (type-builtin? name) (list (cons 'builtin name))))
                (fm (find-resolution-match name))
               ) ;
           (cond ((and (not all?) kw) kw)
                 ((and (not all?) bt) bt)
                 ((eq? fm 'fallthrough)
                  (let* ((matches (append (or kw '()) (or bt '())))
                         (need-files? (or all? (null? matches)))
                         (files (if need-files? (find-executables-in-path name all?) '()))
                        ) ;
                    (append matches (map (lambda (p) (cons 'file p)) files))
                  ) ;let*
                 ) ;
                 (else
                   (let* ((matches (append (or kw '()) (or bt '())))
                          (need-files? (or all? (null? matches)))
                         ) ;
                     (if need-files? (append matches fm) matches)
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
              (cond
               ((sh-find-command-name? name)
                (sh-error-display (string-append "gfsh: type: " name ": not found\n" (sh-find-resolution-message))
                ) ;sh-error-display
               ) ;
               (else (sh-error-display (string-append "gfsh: type: " name ": not found")))
              ) ;cond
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
