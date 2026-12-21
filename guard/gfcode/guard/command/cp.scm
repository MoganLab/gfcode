;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard command cp)
  (import (scheme base) (liii string) (gfcode guard types))
  (export parse-cp cp-permissions)
  (begin

    (define (write-permission path)
      (make-sh-guard-permission 'write path #f)
    ) ;define

    (define (option=? s opt)
      (or (string=? s opt) (string-starts? s (string-append opt "=")))
    ) ;define

    (define (finish target-directory no-target? sources)
      (list (cons 'target-directory target-directory)
        (cons 'no-target? no-target?)
        (cons 'sources (reverse sources))
      ) ;list
    ) ;define

    (define (parse-loop args target-directory no-target? sources)
      (cond ((null? args) (finish target-directory no-target? sources))
            ((not (string? (car args)))
             (parse-loop (cdr args) target-directory no-target? (cons (car args) sources))
            ) ;
            ((string=? (car args) "--")
             (finish target-directory no-target? (append sources (reverse (cdr args))))
            ) ;
            ((option=? (car args) "-t")
             (if (pair? (cdr args))
               (parse-loop (cddr args) (cadr args) no-target? sources)
               (finish (car sources) no-target? sources)
             ) ;if
            ) ;
            ((string-starts? (car args) "--target-directory=")
             (parse-loop (cdr args)
               (string-remove-prefix (car args) "--target-directory=")
               no-target?
               sources
             ) ;parse-loop
            ) ;
            ((or (string=? (car args) "-T")
               (string=? (car args) "--no-target-directory")
               (and (string-starts? (car args) "-")
                 (not (string-starts? (car args) "--"))
                 (string-contains? (string-remove-prefix (car args) "-") "T")
               ) ;and
             ) ;or
             (parse-loop (cdr args) target-directory #t sources)
            ) ;
            ((string-starts? (car args) "-")
             (parse-loop (cdr args) target-directory no-target? sources)
            ) ;
            (else (parse-loop (cdr args) target-directory no-target? (cons (car args) sources))
            ) ;else
      ) ;cond
    ) ;define

    (define (parse-cp argv)
      (parse-loop argv #f #f '())
    ) ;define

    (define (assoc-ref key alist)
      (let ((e (assq key alist)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    (define (cp-target-directory parsed)
      (assoc-ref 'target-directory parsed)
    ) ;define

    (define (cp-no-target? parsed)
      (assoc-ref 'no-target? parsed)
    ) ;define

    (define (cp-sources parsed)
      (or (assoc-ref 'sources parsed) '())
    ) ;define

    (define (cp-permissions parsed)
      (let ((target-dir (cp-target-directory parsed))
            (no-target? (cp-no-target? parsed))
            (sources (cp-sources parsed))
           ) ;
        (cond ((string? target-dir) (list (write-permission target-dir)))
              ((null? sources) (list (write-permission 'unknown-write-target)))
              ((null? (cdr sources)) (list (write-permission 'unknown-write-target)))
              (else
                (let ((dest (car (reverse sources))))
                  (list (write-permission (if (string? dest) dest 'unknown-write-target)))
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
