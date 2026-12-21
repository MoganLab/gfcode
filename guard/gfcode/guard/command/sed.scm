;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard command sed)
  (import (scheme base) (liii list) (liii string) (gfcode guard types))
  (export parse-sed sed-permissions)
  (begin

    (define (write-permission path)
      (make-sh-guard-permission 'write path #f)
    ) ;define

    (define (option=? s opt)
      (or (string=? s opt) (string-starts? s (string-append opt "=")))
    ) ;define

    (define (try-in-place arg rest)
      (cond ((string=? arg "-i") (cons 'in-place rest))
            ((string-starts? arg "-i")
             (let* ((after (string-remove-prefix arg "-i"))
                    (clean (if (string-starts? after "=") (string-remove-prefix after "=") after))
                   ) ;
               (if (string-null? clean) (cons 'in-place rest) (cons clean rest))
             ) ;let*
            ) ;
            ((string=? arg "--in-place") (cons 'in-place rest))
            ((string-starts? arg "--in-place=")
             (cons (string-remove-prefix arg "--in-place=") rest)
            ) ;
            ((and (string-starts? arg "-")
               (not (string-starts? arg "--"))
               (string-contains? (string-remove-prefix arg "-") "i")
             ) ;and
             (cons 'in-place rest)
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    (define (finish in-place? backup-suffix scripts files)
      (list (cons 'in-place? in-place?)
        (cons 'backup-suffix backup-suffix)
        (cons 'scripts scripts)
        (cons 'files files)
      ) ;list
    ) ;define

    (define (parse-loop args in-place? backup-suffix scripts files)
      (cond ((null? args)
             (finish in-place? backup-suffix (reverse scripts) (reverse files))
            ) ;
            ((not (string? (car args)))
             (if (null? scripts)
               (parse-loop (cdr args) in-place? backup-suffix (cons (car args) scripts) files)
               (parse-loop (cdr args) in-place? backup-suffix scripts (cons (car args) files))
             ) ;if
            ) ;
            ((string=? (car args) "--")
             (let ((operands (cdr args)) (prior-files (reverse files)))
               (if (null? operands)
                 (finish in-place? backup-suffix (reverse scripts) prior-files)
                 (if (null? scripts)
                   (finish in-place?
                     backup-suffix
                     (append (reverse scripts) (list (car operands)))
                     (append prior-files (cdr operands))
                   ) ;finish
                   (finish in-place? backup-suffix (reverse scripts) (append prior-files operands))
                 ) ;if
               ) ;if
             ) ;let
            ) ;
            ((option=? (car args) "-e")
             (if (pair? (cdr args))
               (parse-loop (cddr args)
                 in-place?
                 backup-suffix
                 (cons (cadr args) scripts)
                 files
               ) ;parse-loop
               (finish in-place? backup-suffix (reverse scripts) (reverse files))
             ) ;if
            ) ;
            ((option=? (car args) "-f")
             (if (pair? (cdr args))
               (parse-loop (cddr args)
                 in-place?
                 backup-suffix
                 (cons (cadr args) scripts)
                 files
               ) ;parse-loop
               (finish in-place? backup-suffix (reverse scripts) (reverse files))
             ) ;if
            ) ;
            ((string-starts? (car args) "-e")
             (parse-loop (cdr args)
               in-place?
               backup-suffix
               (cons (string-remove-prefix (car args) "-e") scripts)
               files
             ) ;parse-loop
            ) ;
            ((string-starts? (car args) "-f")
             (parse-loop (cdr args)
               in-place?
               backup-suffix
               (cons (string-remove-prefix (car args) "-f") scripts)
               files
             ) ;parse-loop
            ) ;
            ((string-starts? (car args) "--expression=")
             (parse-loop (cdr args)
               in-place?
               backup-suffix
               (cons (string-remove-prefix (car args) "--expression=") scripts)
               files
             ) ;parse-loop
            ) ;
            ((string-starts? (car args) "--file=")
             (parse-loop (cdr args)
               in-place?
               backup-suffix
               (cons (string-remove-prefix (car args) "--file=") scripts)
               files
             ) ;parse-loop
            ) ;
            (else
              (let ((ip (try-in-place (car args) (cdr args))))
                (cond
                  (ip
                    (let ((suffix (car ip)))
                      (cond ((eq? suffix 'in-place)
                             (parse-loop (cdr ip) #t (if in-place? backup-suffix #f) scripts files)
                            ) ;
                            ((string? suffix) (parse-loop (cdr ip) #t suffix scripts files))
                            (else (parse-loop (cdr ip) in-place? backup-suffix scripts files))
                      ) ;cond
                    ) ;let
                  ) ;ip
                  ((string-starts? (car args) "-")
                   (parse-loop (cdr args) in-place? backup-suffix scripts files)
                  ) ;
                  ((null? scripts)
                   (parse-loop (cdr args) in-place? backup-suffix (cons (car args) scripts) files)
                  ) ;
                  (else (parse-loop (cdr args) in-place? backup-suffix scripts (cons (car args) files))
                  ) ;else
                ) ;cond
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (parse-sed argv)
      (parse-loop argv #f #f '() '())
    ) ;define

    (define (assoc-ref key alist)
      (let ((e (assq key alist)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    (define (sed-files parsed)
      (assoc-ref 'files parsed)
    ) ;define

    (define (sed-in-place? parsed)
      (assoc-ref 'in-place? parsed)
    ) ;define

    (define (sed-backup parsed)
      (assoc-ref 'backup-suffix parsed)
    ) ;define

    (define (sed-permissions parsed)
      (if (not (sed-in-place? parsed))
        '()
        (let ((files (sed-files parsed)) (suffix (sed-backup parsed)))
          (if (null? files)
            (list (write-permission 'unknown-write-target))
            (append-map
              (lambda (f)
                (let ((target (if (string? f) f 'unknown-write-target)))
                  (if (string? suffix)
                    (list (write-permission target)
                      (write-permission (if (string? f) (string-append f suffix) 'unknown-write-target)
                      ) ;write-permission
                    ) ;list
                    (list (write-permission target))
                  ) ;if
                ) ;let
              ) ;lambda
              files
            ) ;append-map
          ) ;if
        ) ;let
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
