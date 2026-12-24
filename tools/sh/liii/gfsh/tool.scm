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

(define-library (liii gfsh tool)
  (import (scheme base)
    (scheme process-context)
    (scheme file)
    (scheme read)
    (scheme write)
    (liii os)
    (liii path)
    (liii string)
    (liii goldfmt stem)
    (liii gfsh parser)
    (liii gfsh stem)
    (liii gfsh eval)
    (liii gfsh state)
  ) ;import
  (export gfsh-main sh-ensure-home! run-gfsh-cli run-gfsh-cli-safely main)
  (begin

    (define (sh-ensure-home!)
      (when (os-windows?)
        (let ((home (getenv "HOME")) (profile (getenv "USERPROFILE")))
          (when (and (or (not home) (string=? home "")) profile (not (string=? profile "")))
            (putenv "HOME" profile)
          ) ;when
        ) ;let
      ) ;when
      (getenv "HOME")
    ) ;define

    (define (strip-sh-prefix args)
      (cond
       ((and (pair? args)
          (or (string=? (car args) "sh") (string=? (car args) "sh.exe"))
        ) ;and
        (cdr args)
       ) ;
       ((and (pair? args)
          (string=? (car args) "run")
          (pair? (cdr args))
          (string=? (cadr args) "liii.gfsh.tool")
        ) ;and
        (cddr args)
       ) ;
       (else args)
      ) ;cond
    ) ;define

    (define (ast->string ast)
      (let ((p (open-output-string)))
        (write ast p)
        (get-output-string p)
      ) ;let
    ) ;define

    (define (handle-convert src dst)
      (cond
       ((string-ends? src ".bash")
        (let* ((bash-text (path-read-text src))
               (stem (bash->sh-stem bash-text))
               (fmt-stem-str (format-stem-string (ast->string stem)))
              ) ;
          (if dst
            (begin
              (path-write-text dst fmt-stem-str)
              0
            ) ;begin
            (begin
              (display fmt-stem-str)
              (newline)
              0
            ) ;begin
          ) ;if
        ) ;let*
       ) ;
       ((or (string-ends? src ".sh.stem") (string-ends? src ".stem"))
        (let* ((stem (call-with-input-file src sh-stem-read-all))
               (bash-text (sh-stem->bash stem))
              ) ;
          (if dst
            (begin
              (path-write-text dst (string-append bash-text "\n"))
              0
            ) ;begin
            (begin
              (display bash-text)
              (newline)
              0
            ) ;begin
          ) ;if
        ) ;let*
       ) ;
       (else (display (string-append "gfsh error: unsupported file format for --convert: " src "\n")
             ) ;display
         1
       ) ;else
      ) ;cond
    ) ;define

    (define (run-gfsh-cli args)
      (cond ((null? args)
             (display "Usage: gf sh [--convert src [dst]] | [script.sh.stem] | [-c \"command\"]\n"
             ) ;display
             0
            ) ;
            ((member (car args) '("-h" "--help"))
             (display "gf sh - Goldfish Shell CLI tool\n")
             (display "Usage:\n")
             (display "  gf sh --convert <src> [dst]    Convert between .bash and .sh.stem\n"
             ) ;display
             (display "  gf sh <script.sh.stem>         Execute stem script file\n")
             (display "  gf sh <script.bash>         Convert and execute bash script file\n")
             (display "  gf sh -c \"<bash command>\"      Execute inline bash command\n")
             0
            ) ;
            ((string=? (car args) "--convert")
             (if (< (length args) 2)
               (begin
                 (display "gfsh error: --convert requires a source file\n")
                 1
               ) ;begin
               (let ((src (cadr args)) (dst (if (> (length args) 2) (caddr args) #f)))
                 (handle-convert src dst)
               ) ;let
             ) ;if
            ) ;
            ((string=? (car args) "-c")
             (if (< (length args) 2)
               (begin
                 (display "gfsh error: -c requires a command string\n")
                 1
               ) ;begin
               (sh-stem-eval (bash->sh-stem (cadr args)))
             ) ;if
            ) ;
            ((or (string-ends? (car args) ".sh.stem") (string-ends? (car args) ".stem"))
             (sh-stem-eval-file (car args))
            ) ;
            ((string-starts? (car args) "(")
             (let ((stem (guard (e (#t #f)) (read (open-input-string (car args))))))
               (if (and (pair? stem) (symbol? (car stem)))
                 (sh-stem-eval stem)
                 (sh-stem-eval (bash->sh-stem (string-join args " ")))
               ) ;if
             ) ;let
            ) ;
            ((and (string-ends? (car args) ".bash") (file-exists? (car args)))
             (sh-stem-eval (bash->sh-stem (path-read-text (car args))))
            ) ;
            (else (sh-stem-eval (bash->sh-stem (string-join args " "))))
      ) ;cond
    ) ;define

    (define (gfsh-command-text args)
      (cond
       ((and (pair? args) (string=? (car args) "-c") (pair? (cdr args))) (cadr args))
       ((and (pair? args)
          (or (string-ends? (car args) ".sh.stem")
            (string-ends? (car args) ".stem")
            (string-ends? (car args) ".bash")
          ) ;or
        ) ;and
        #f
       ) ;
       (else (string-join args " "))
      ) ;cond
    ) ;define

    (define (gfsh-msys-rewrite e cmd-text)
      (let ((msg (if (error-object? e) (error-object-message e) e)))
        (let ((target (sh-msys-error-target msg)))
          (and target
            (sh-msys-drive-path? target)
            (sh-msys-rewrite-command cmd-text target)
          ) ;and
        ) ;let
      ) ;let
    ) ;define

    (define (run-gfsh-cli-safely args)
      (sh-ensure-home!)
      (let ((cmd-text (gfsh-command-text args)))
        (guard
          (e
           (#t
             (let ((msg (if (error-object? e) (error-object-message e) e)))
               (unless (and (string? msg) (string-starts? msg "gfsh: "))
                 (display "gfsh error: " *stderr*)
               ) ;unless
               (display msg *stderr*)
               (let ((rewrite (gfsh-msys-rewrite e cmd-text)))
                 (when rewrite
                   (display "\nTry:\n" *stderr*)
                   (display rewrite *stderr*)
                 ) ;when
               ) ;let
             ) ;let
             (newline *stderr*)
             1
           ) ;
          ) ;e
          (run-gfsh-cli args)
        ) ;guard
      ) ;let
    ) ;define

    (define (gfsh-main)
      (run-gfsh-cli-safely (strip-sh-prefix (cdr (command-line))))
    ) ;define

    (define (main)
      (exit (gfsh-main))
    ) ;define

  ) ;begin
) ;define-library
