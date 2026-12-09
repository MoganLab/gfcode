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

;; gfsh `command` 内建命令实现：bash `command [-pVv] name [arg ...]` 子集，
;; 含参数解析与命令头查找（原 (liii gfsh command-parse) 已并入）。
;; 执行模式经 dispatch 回调分派，打破与 (liii gfsh command) 的循环依赖。
;; 语义/安全/循环依赖/各函数细节见 tests/liii/gfsh/builtin/command/README.md。

(define-library (liii gfsh builtin command)
  (import (scheme base)
    (scheme char)
    (scheme write)
    (srfi srfi-1)
    (srfi srfi-13)
    (liii os)
    (liii string)
    (liii gfsh builtin)
    (liii gfsh builtin type)
    (liii gfsh lookup)
    (liii gfsh redirect-scope)
    (liii gfsh state)
    (liii gfsh scoop)
  ) ;import
  (export command-parse-args command-standard-head
    command-standard-path-executable command-not-found? eval-command
    eval-command-query
  ) ;export
  (begin

    (define (bare-head? head)
      (and (string? head) (not (path-with-dir? head)))
    ) ;define

    (define (command-not-found? head)
      (and (bare-head? head) (null? (find-executables-in-path head #f)))
    ) ;define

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

    (define (command-option-arg? arg)
      (and (string? arg) (> (string-length arg) 1) (char=? (string-ref arg 0) #\-))
    ) ;define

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

    (define (command-standard-path)
      (if (os-windows?)
        (let ((root (or (getenv "SystemRoot") (getenv "WINDIR") "C:\\Windows")))
          (string-append root "\\system32;" root ";" root "\\System32\\Wbem")
        ) ;let
        "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
      ) ;if
    ) ;define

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

    (define (eval-command args opts ev dispatch)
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
                    (dispatch head-name rest opts std)
                  ) ;let
                ) ;let
              ) ;else
        ) ;cond
      ) ;let-values
    ) ;define

    (define (command-type-kind name)
      (let ((out (with-output-to-string (lambda () (eval-type (list "-t" "--" name))))))
        (if (string-null? out) #f (string-trim-right out char-whitespace?))
      ) ;let
    ) ;define

    (define (command-type-path name)
      (string-trim-right
        (with-output-to-string (lambda () (eval-type (list "-p" "--" name))))
        char-whitespace?
      ) ;string-trim-right
    ) ;define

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
