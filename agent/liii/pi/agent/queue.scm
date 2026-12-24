;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi agent queue)
  (export make-pi-message-queue pi-message-queue? pi-queue-empty?
    pi-queue-length pi-queue-idle? pi-queue-busy? pi-queue-cancelling?
    pi-queue-items pi-queue-enqueue! pi-queue-dequeue-next!
    pi-queue-finish-task! pi-queue-set-busy! pi-queue-set-cancelling!
    pi-queue-restore-all! make-pi-pending-queue pi-pending-queue?
    pi-pending-mode pi-pending-mode-set! pi-pending-empty? pi-pending-length
    pi-pending-items pi-pending-enqueue! pi-pending-peek pi-pending-drain!
    pi-pending-clear!
  ) ;export
  (import (scheme base) (liii queue) (liii error))
  (begin

    (define-record-type <pi-message-queue>
      (%make-pi-message-queue status items)
      pi-message-queue?
      (status %pi-queue-status %pi-queue-status-set!)
      (items %pi-queue-items)
    ) ;define-record-type

    (define (make-pi-message-queue)
      (%make-pi-message-queue 'idle (make-list-queue '()))
    ) ;define

    (define (pi-queue-empty? q)
      (list-queue-empty? (%pi-queue-items q))
    ) ;define

    (define (pi-queue-length q)
      (length (list-queue-list (%pi-queue-items q)))
    ) ;define

    (define (pi-queue-idle? q)
      (eq? (%pi-queue-status q) 'idle)
    ) ;define

    (define (pi-queue-busy? q)
      (eq? (%pi-queue-status q) 'busy)
    ) ;define

    (define (pi-queue-cancelling? q)
      (eq? (%pi-queue-status q) 'cancelling)
    ) ;define

    (define (pi-queue-items q)
      (list-queue-list (%pi-queue-items q))
    ) ;define

    (define (pi-queue-enqueue! q msg)
      (list-queue-add-back! (%pi-queue-items q) msg)
      (pi-queue-length q)
    ) ;define

    (define (pi-queue-dequeue-next! q)
      (cond ((not (pi-queue-idle? q)) #f)
            ((pi-queue-empty? q) #f)
            (else (%pi-queue-status-set! q 'busy)
              (list-queue-remove-front! (%pi-queue-items q))
            ) ;else
      ) ;cond
    ) ;define

    (define (pi-queue-finish-task! q)
      (%pi-queue-status-set! q 'idle)
    ) ;define

    (define (pi-queue-set-busy! q)
      (%pi-queue-status-set! q 'busy)
    ) ;define

    (define (pi-queue-set-cancelling! q)
      (%pi-queue-status-set! q 'cancelling)
    ) ;define

    (define (pi-queue-restore-all! q)
      (list-queue-remove-all! (%pi-queue-items q))
    ) ;define

    (define-record-type <pi-pending-queue>
      (%make-pi-pending-queue mode items)
      pi-pending-queue?
      (mode %pi-pending-queue-mode %pi-pending-queue-mode-set!)
      (items %pi-pending-queue-items)
    ) ;define-record-type

    (define (%pi-pending-check-mode mode)
      (if (memq mode '(one-at-a-time all))
        mode
        (type-error (string-append "pi-pending-mode-set!: expected 'one-at-a-time or 'all, got "
                      (object->string mode)
                    ) ;string-append
        ) ;type-error
      ) ;if
    ) ;define

    (define (make-pi-pending-queue)
      (%make-pi-pending-queue 'one-at-a-time (make-list-queue '()))
    ) ;define

    (define (pi-pending-mode q)
      (%pi-pending-queue-mode q)
    ) ;define

    (define (pi-pending-mode-set! q mode)
      (%pi-pending-queue-mode-set! q (%pi-pending-check-mode mode))
    ) ;define

    (define (pi-pending-empty? q)
      (list-queue-empty? (%pi-pending-queue-items q))
    ) ;define

    (define (pi-pending-length q)
      (length (list-queue-list (%pi-pending-queue-items q)))
    ) ;define

    (define (pi-pending-items q)
      (list-queue-list (%pi-pending-queue-items q))
    ) ;define

    (define (pi-pending-enqueue! q msg)
      (list-queue-add-back! (%pi-pending-queue-items q) msg)
      (pi-pending-length q)
    ) ;define

    (define (pi-pending-peek q)
      (if (eq? (%pi-pending-queue-mode q) 'all)
        (pi-pending-items q)
        (let ((items (pi-pending-items q)))
          (if (pair? items) (list (car items)) '())
        ) ;let
      ) ;if
    ) ;define

    (define (pi-pending-drain! q)
      (let ((picked (pi-pending-peek q)))
        (if (null? picked)
          '()
          (let loop
            ((rest picked))
            (list-queue-remove-front! (%pi-pending-queue-items q))
            (if (pair? (cdr rest)) (loop (cdr rest)))
          ) ;let
        ) ;if
        picked
      ) ;let
    ) ;define

    (define (pi-pending-clear! q)
      (list-queue-remove-all! (%pi-pending-queue-items q))
    ) ;define

  ) ;begin
) ;define-library
