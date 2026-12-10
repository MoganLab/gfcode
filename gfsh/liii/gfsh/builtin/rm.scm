(define-library (liii gfsh builtin rm)
  (import (scheme base)
    (srfi srfi-1)
    (srfi srfi-13)
    (liii os)
    (liii path)
    (liii path stat)
    (liii sys)
    (liii subprocess run)
    (liii gfsh builtin)
    (liii gfsh builtin recycle-bin)
  ) ;import
  (export rm-worker-command eval-builtin-rm)
  (begin
    ;; Keep the worker location independent of cd and PATH. All command contexts
    ;; pass the expanded operands as argv, never as Scheme or shell source.
    (define here (path-parent (path (library-file))))
    (define domain (path-parent (path-parent (path-parent here))))
    (define (rm-worker-command args)
      (append (list (executable)
                "-I"
                (path->string domain)
                (path->string (path-join here "recycle.scm"))
              ) ;list
        args
      ) ;append
    ) ;define

    (define (reject message)
      (sh-error-display (string-append "rm: " message))
      1
    ) ;define
    (define (move-to-trash absolute st)
      (cond ((os-macos?) (run (list "/usr/bin/trash" "-s" absolute) :stderr 'tee))
            ((os-linux?) (run (list "/usr/bin/gio" "trash" "--" absolute) :stderr 'tee))
            ((os-windows?) (windows-recycle absolute st))
            (else (reject "no safe trash backend"))
      ) ;cond
    ) ;define

    (define (separator? ch)
      (or (char=? ch #\/) (and (os-windows?) (char=? ch #\\)))
    ) ;define
    (define (operand-path raw)
      (let* ((s (string-trim-right raw separator?))
             (tail
               (substring s (+ 1 (or (string-index-right s separator?) -1)))
             ) ;tail
             (p (path-absolute (path s)))
            ) ;
        (and (not (string-index raw (integer->char 0)))
          (not (member tail '("" "." "..")))
          (not (path=? p (path-parent p)))
          (not (member ".." (vector->list (path-parts p))))
          (path->string p)
        ) ;and
      ) ;let*
    ) ;define

    (define (move-one name recursive? force? move)
      (guard
        (e
         (#t
           (reject (string-append name
                     ": "
                     (if (error-object? e) (error-object-message e) (format #f "~A" e))
                   ) ;string-append
           ) ;reject
         ) ;
        ) ;e
        (let* ((p (operand-path name))
               (st
                 (and p
                   (catch 'file-not-found-error (lambda () (path-stat p)) (lambda ignored #f))
                 ) ;and
               ) ;st
              ) ;
          (cond ((not p) (reject (string-append "unsafe operand: " name)))
                ((not st) (if force? 0 (reject (string-append "not found: " name))))
                ((and (path-stat-dir? st) (not recursive?))
                 (reject (string-append "directory requires -r: " name))
                ) ;
                ((zero? (move p st)) 0)
                (else (reject (string-append "cannot recycle: " name)))
          ) ;cond
        ) ;let*
      ) ;guard
    ) ;define

    (define (process-paths paths r f move)
      (if (and (null? paths) (not f))
        (reject "missing operand")
        (fold (lambda (name status) (max status (move-one name r f move))) 0 paths)
      ) ;if
    ) ;define
    (define* (eval-builtin-rm args (move move-to-trash))
      (let loop
        ((args args) (paths '()) (r #f) (f #f))
        (cond ((null? args) (process-paths (reverse paths) r f move))
              ((equal? (car args) "--")
               (process-paths (append (reverse paths) (cdr args)) r f move)
              ) ;
              ((and (string-prefix? "-" (car args)) (> (string-length (car args)) 1))
               (let ((flags (substring (car args) 1)))
                 (if
                   (string-every (lambda (c) (memv c '(#\r #\f))) flags)
                   (loop (cdr args)
                     paths
                     (or r (string-index flags #\r))
                     (or f (string-index flags #\f))
                   ) ;loop
                   (reject (string-append "unknown option: " (car args)))
                 ) ;if
               ) ;let
              ) ;
              (else (loop (cdr args) (cons (car args) paths) r f))
        ) ;cond
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
