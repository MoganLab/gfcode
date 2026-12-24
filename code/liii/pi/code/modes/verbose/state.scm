;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code modes verbose state)
  (import (scheme base))
  (export ensure-message-slots %thinking-box)
  (begin

    (define (ensure-message-slots turn-box)
      (when (null? (cdr turn-box))
        (set-cdr! turn-box (list ""))
      ) ;when
      (when (null? (cddr turn-box))
        (set-cdr! (cdr turn-box) (list #f))
      ) ;when
      (when (null? (cdddr turn-box))
        (set-cdr! (cddr turn-box) (list (vector #f 0 0)))
      ) ;when
    ) ;define

    (define (%thinking-box turn-box)
      (if (pair? turn-box)
        (begin
          (ensure-message-slots turn-box)
          (cadddr turn-box)
        ) ;begin
        #f
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
