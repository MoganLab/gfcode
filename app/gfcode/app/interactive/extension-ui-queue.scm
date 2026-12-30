(define-library (gfcode app interactive extension-ui-queue)
  (export extension-ui-queue-add! extension-ui-queue-install!
    extension-ui-queue-drain! extension-ui-queue-dismiss!
  ) ;export
  (import (scheme base)
    (liii list)
    (liii go)
    (liii tui component)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive app-view)
  ) ;import
  (begin
    (define extension-ui-queue-key "extension-ui-queue")

    (register-extension-ui-slot-release-hook!
      (lambda (app) (extension-ui-queue-drain! app))
    ) ;register-extension-ui-slot-release-hook!

    (define (queue app)
      (extension-ui-state-ref (%pi-app-extension-ui app)
        'queue
        extension-ui-queue-key
      ) ;extension-ui-state-ref
    ) ;define

    (define (extension-ui-queue-add! app install answers)
      (let ((pending (or (queue app) '())))
        (extension-ui-state-set! (%pi-app-extension-ui app)
          'queue
          extension-ui-queue-key
          (append pending (list (cons install (lambda () (chan-send! answers #f 0)))))
        ) ;extension-ui-state-set!
      ) ;let
    ) ;define

    (define (extension-ui-queue-install! app install answers)
      (cond ((not (pi-app-active-selector app)) (install))
            ((pi-app-view-active? app) (pi-app-suspend-view! app) (install))
            (else (extension-ui-queue-add! app install answers))
      ) ;cond
    ) ;define

    (define (extension-ui-queue-drain! app)
      (let loop
        ()
        (let ((pending (queue app)))
          (when (and (pair? pending) (not (pi-app-active-selector app)))
            (extension-ui-state-set! (%pi-app-extension-ui app)
              'queue
              extension-ui-queue-key
              (cdr pending)
            ) ;extension-ui-state-set!
            ((caar pending))
            (loop)
          ) ;when
        ) ;let
      ) ;let
      (pi-app-restore-view! app)
    ) ;define

    (define (extension-ui-queue-dismiss! app)
      (let ((pending (queue app)))
        (extension-ui-state-set! (%pi-app-extension-ui app)
          'queue
          extension-ui-queue-key
          #f
        ) ;extension-ui-state-set!
        (for-each (lambda (request) ((cdr request))) (or pending '()))
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
