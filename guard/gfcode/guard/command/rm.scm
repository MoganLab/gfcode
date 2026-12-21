;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard command rm)
  (import (scheme base) (liii string) (gfcode guard types))
  (export parse-rm rm-permissions)
  (begin

    (define (write-permission path)
      (make-sh-guard-permission 'write path #t)
    ) ;define

    (define (finish operands)
      (list (cons 'operands (reverse operands)))
    ) ;define

    (define (parse-loop args operands)
      (cond ((null? args) (finish operands))
            ((not (string? (car args))) (parse-loop (cdr args) (cons (car args) operands)))
            ((string=? (car args) "--")
             (list (cons 'operands (append (reverse operands) (cdr args))))
            ) ;
            ((string-starts? (car args) "-") (parse-loop (cdr args) operands))
            (else (parse-loop (cdr args) (cons (car args) operands)))
      ) ;cond
    ) ;define

    (define (parse-rm argv)
      (parse-loop argv '())
    ) ;define

    (define (assoc-ref key alist)
      (let ((e (assq key alist)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    (define (rm-operands parsed)
      (or (assoc-ref 'operands parsed) '())
    ) ;define

    (define (rm-permissions parsed)
      (let ((operands (rm-operands parsed)))
        (if (null? operands)
          (list (make-sh-guard-permission 'write 'unknown-write-target #t))
          (map
            (lambda (o) (write-permission (if (string? o) o 'unknown-write-target)))
            operands
          ) ;map
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
