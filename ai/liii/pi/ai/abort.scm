;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai abort)
  (export pi-abort-arm-chan! pi-abort-reset! pi-aborted? pi-abort-armed?
    pi-abort-wait
  ) ;export
  (import (scheme base) (liii go) (liii time))
  (begin

    (define *abort-chan* #f)

    (define *aborted?* #f)

    (define (pi-abort-armed?)
      (and *abort-chan* #t)
    ) ;define

    (define (pi-abort-wait seconds)
      (cond ((not *abort-chan*) (sleep seconds))
            (*aborted?* #t)
            ((chan-recv! *abort-chan* (exact (ceiling (* seconds 1000))) #f)
             (set! *aborted?* #t)
            ) ;
      ) ;cond
    ) ;define

    (define* (pi-abort-arm-chan! ch (drain? #t))
      (let drain-loop
        ()
        (when (and drain? (chan-try-recv! ch #f))
          (drain-loop)
        ) ;when
      ) ;let
      (set! *abort-chan* ch)
      (set! *aborted?* #f)
    ) ;define*

    (define (pi-abort-reset!)
      (set! *abort-chan* #f)
      (set! *aborted?* #f)
    ) ;define

    (define (pi-aborted?)
      (when (and (not *aborted?*) *abort-chan*)
        (when (chan-try-recv! *abort-chan* #f)
          (set! *aborted?* #t)
        ) ;when
      ) ;when
      *aborted?*
    ) ;define

  ) ;begin
) ;define-library
