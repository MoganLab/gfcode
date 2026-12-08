;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core tools bash gfsh)
  (import (scheme base)
    (scheme file)
    (liii os)
    (liii sys)
    (liii path)
    (liii string)
    (liii gfsh parser)
    (liii gfsh state)
  ) ;import
  (export pi-find-gf-path current-pi-bash-gfsh pi-gfsh-parse-and-check-safety
    pi-make-gfsh-exec-argv
  ) ;export
  (begin

    (define %self-source-file (library-file))

    (define (pi-find-gf-path)
      (let ((p (guard (e (#t #f)) (and (procedure? executable) (executable)))))
        (if (and p (string? p) (not (string-null? p)))
          p
          (if (os-windows?) "gf.exe" "gf")
        ) ;if
      ) ;let
    ) ;define

    (define current-pi-bash-gfsh (make-parameter #f))

    (define (%find-repo-root)
      (and %self-source-file
        (let loop
          ((p (path %self-source-file)) (depth 0))
          (cond ((> depth 8) #f)
                ((path-file? (path-join p "gfproject.json")) (path->string p))
                (else (loop (path-parent p) (+ depth 1)))
          ) ;cond
        ) ;let
      ) ;and
    ) ;define

    (define (%clean-gfsh-parse-error msg)
      (if (string-starts? msg "gfsh: ") (substring msg 6 (string-length msg)) msg)
    ) ;define

    (define (pi-gfsh-parse-and-check-safety command)
      (let ((p
              (guard
                (e
                 (#t
                   (cons 'parse-error
                     (if (error-object? e) (error-object-message e) (object->string e))
                   ) ;cons
                 ) ;
                ) ;e
                (bash->sh-stem command)
              ) ;guard
            ) ;p
           ) ;
        (if (and (pair? p) (eq? (car p) 'parse-error))
          (cons 'parse-error (%clean-gfsh-parse-error (cdr p)))
          (let ((s
                  (guard
                    (e
                     (#t
                       (cons 'exec-error
                         (if (error-object? e) (error-object-message e) (object->string e))
                       ) ;cons
                     ) ;
                    ) ;e
                    (sh-check-safety! p)
                    #f
                  ) ;guard
                ) ;s
               ) ;
            (or s (cons 'ok p))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (pi-make-gfsh-exec-argv command)
      (let ((root (%find-repo-root)) (gf (pi-find-gf-path)))
        (if root
          (let ((bp (lambda (sub) (path->string (path-join (path root) sub)))))
            (list gf
              "-A"
              (bp "bash")
              "-A"
              (bp "gfsh")
              "-A"
              (bp "tools/sh")
              "-e"
              (string-append "(import (scheme base) (scheme process-context) (liii gfsh tool)) "
                "(exit (run-gfsh-cli-safely (list \"-c\" "
                (object->string command)
                ")))"
              ) ;string-append
            ) ;list
          ) ;let
          (list gf "sh" "-c" command)
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
