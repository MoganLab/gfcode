(define-library (gfcode app interactive extension-ui-queue)
  (export extension-ui-queue-add! extension-ui-queue-install!
    extension-ui-queue-drain! extension-ui-queue-dismiss!
    extension-ui-queue-prune! extension-ui-reply!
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
    (define-record-type <pending-ui>
      (make-pending-ui install answers)
      pending-ui?
      (install pending-ui-install)
      (answers pending-ui-answers)
    ) ;define-record-type

    (define* (extension-ui-reply! answers value (timeout-ms 1000))
      (and (not (chan-closed? answers))
        (catch 'value-error
          (lambda () (chan-send! answers value timeout-ms))
          (lambda (tag . args) (if (chan-closed? answers) #f (apply error tag args)))
        ) ;catch
      ) ;and
    ) ;define*

    (define extension-ui-queue-key "extension-ui-queue")

    (define (queue app)
      (or (extension-ui-state-ref (%pi-app-extension-ui app)
            'queue
            extension-ui-queue-key
          ) ;extension-ui-state-ref
        '()
      ) ;or
    ) ;define

    (define (set-queue! app pending)
      (extension-ui-state-set! (%pi-app-extension-ui app)
        'queue
        extension-ui-queue-key
        (and (pair? pending) pending)
      ) ;extension-ui-state-set!
    ) ;define

    (define (extension-ui-queue-add! app install answers)
      (set-queue! app (append (queue app) (list (make-pending-ui install answers))))
    ) ;define

    (define (%install-with-view-suspend! app install)
      (pi-app-suspend-view! app)
      (let ((res (catch #t
                   (lambda () (install))
                   (lambda args (extension-ui-queue-drain! app) (apply error args))
                 ) ;catch
            ) ;res
           ) ;
        (unless (pi-app-active-selector app)
          (extension-ui-queue-drain! app)
        ) ;unless
        res
      ) ;let
    ) ;define

    (define (extension-ui-queue-install! app install answers)
      (cond ((chan-closed? answers) #f)
            ((not (pi-app-active-selector app)) (install))
            ((pi-app-view-active? app) (%install-with-view-suspend! app install))
            (else (extension-ui-queue-add! app install answers))
      ) ;cond
    ) ;define

    (define (withdrawn? request)
      (chan-closed? (pending-ui-answers request))
    ) ;define

    (define (extension-ui-queue-drain! app)
      (let loop
        ()
        (let ((pending (queue app)))
          (when (and (pair? pending) (not (pi-app-active-selector app)))
            (set-queue! app (cdr pending))
            (unless (withdrawn? (car pending))
              ((pending-ui-install (car pending)))
            ) ;unless
            (loop)
          ) ;when
        ) ;let
      ) ;let
      (pi-app-restore-view! app)
    ) ;define

    (register-extension-ui-slot-release-hook! extension-ui-queue-drain!)

    (define (extension-ui-queue-prune! app)
      (let ((pending (queue app)))
        (when (any withdrawn? pending)
          (set-queue! app (remove withdrawn? pending))
        ) ;when
      ) ;let
      (let* ((sel (pi-app-active-selector app))
             (data (and (component? sel) (component-data sel)))
             (reply (and (list? data) (assq 'extension-ui-reply data)))
            ) ;
        (and (pair? reply)
          (chan? (cdr reply))
          (chan-closed? (cdr reply))
          (let ((finish
                  (if (eq? (car data) 'extension-custom)
                    (and (>= (length data) 3) (caddr data))
                    (cdr (or (assq 'extension-ui-request data) '(#f . #f)))
                  ) ;if
                ) ;finish
               ) ;
            (and (procedure? finish) (finish #f))
          ) ;let
        ) ;and
      ) ;let*
    ) ;define

    (define* (extension-ui-queue-dismiss! app (result #f))
      (let ((pending (queue app)))
        (set-queue! app '())
        (for-each (lambda (request) (extension-ui-reply! (pending-ui-answers request) result 0))
          pending
        ) ;for-each
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
