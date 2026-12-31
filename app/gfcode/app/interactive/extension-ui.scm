(define-library (gfcode app interactive extension-ui)
  (export make-extension-ui handle-extension-ui! handle-extension-custom!
    extension-ui-escape-disabled? extension-ui-escape-no-abort?
    register-extension-component-factory! extension-component->component
    dismiss-extension-custom! dismiss-extension-ui-requests!
  ) ;export
  (import (scheme base)
    (liii go)
    (liii uuid)
    (liii list)
    (liii string)
    (liii time)
    (liii date-time)
    (only (liii tui) editor-set-text!)
    (liii tui component)
    (liii pi ai abort)
    (liii pi code core extensions render)
    (liii pi code core extensions cancel)
    (gfcode app interactive views theme)
    (gfcode app interactive footer)
    (gfcode app interactive app-todos)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive extension-ui-queue)
    (gfcode app interactive extension-ui-selector)
    (gfcode app interactive review-control)
    (gfcode app interactive plan-control)
  ) ;import
  (begin
    (define %mode-hint-sep " · ")

    (define (%dim-mode-status text)
      (let ((idx (string-position %mode-hint-sep text)))
        (if (not idx)
          text
          (string-append (substring text 0 idx)
            %fg-dim
            (substring text idx (string-length text))
            %ansi-reset
          ) ;string-append
        ) ;if
      ) ;let
    ) ;define

    (define (%request-timeout-ms args default-timeout-ms)
      (let* ((non-chan (remove chan? args))
             (opts (and (> (length non-chan) 2) (last non-chan)))
             (entry (and (pair? opts) (assq 'timeout opts)))
            ) ;
        (if entry
          (let ((v (cdr entry)))
            (cond ((not v) #f)
                  ((and (exact-integer? v) (positive? v)) v)
                  (else (error 'type-error "timeout must be a positive integer or #f"))
            ) ;cond
          ) ;let
          default-timeout-ms
        ) ;if
      ) ;let*
    ) ;define

    (define %ui-timeout 'extension-ui-wait-timeout)

    (define %ui-shutdown 'extension-ui-shutdown-dismiss)

    (define (cancel-ui-request!)
      (error %extension-ui-cancelled-error-tag "UI request cancelled")
    ) ;define

    (define (%await-ui-reply! answers timeout-ms)
      (let ((deadline (and timeout-ms (+ (current-monotonic-millis) timeout-ms))))
        (let loop
          ()
          (cond ((pi-aborted?) (chan-close! answers) (cancel-ui-request!))
                ((and deadline (<= (- deadline (current-monotonic-millis)) 0)) #f)
                (else
                  (let* ((remaining (and deadline (- deadline (current-monotonic-millis))))
                         (wait-ms (if remaining (min 200 (max 1 remaining)) 200))
                         (v (chan-recv! answers wait-ms %ui-timeout))
                        ) ;
                    (cond ((or (eq? v %ui-shutdown) (eof-object? v)) (cancel-ui-request!))
                          ((pi-aborted?) (chan-close! answers) (cancel-ui-request!))
                          ((eq? v %ui-timeout) (loop))
                          (else v)
                    ) ;cond
                  ) ;let*
                ) ;else
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define* (make-extension-ui events answers (custom-timeout-ms 300000))
      (define (request event timeout-ms)
        (when (pi-aborted?)
          (cancel-ui-request!)
        ) ;when
        (let ((reply (make-chan 1)))
          (and (chan-send! events (append event (list reply)) 2000)
            (%await-ui-reply! reply timeout-ms)
          ) ;and
        ) ;let
      ) ;define
      (define (dispatch key wait?)
        (lambda args
          (let ((event (cons 'extension_ui (cons key args))))
            (if wait?
              (request event (%request-timeout-ms args custom-timeout-ms))
              (chan-send! events event 2000)
            ) ;if
          ) ;let
        ) ;lambda
      ) ;define
      (define (widget-dispatch title value . options)
        (and
          (chan-send! events
            (cons 'extension_ui (cons 'widget (cons title (cons value options))))
            2000
          ) ;chan-send!
          #t
        ) ;and
      ) ;define
      (define (custom-dispatch factory-name args)
        (request (list 'extension_custom (uuid4) factory-name args) custom-timeout-ms)
      ) ;define
      (list (cons 'select (dispatch 'select #t))
        (cons 'editor (dispatch 'editor #t))
        (cons 'preview (dispatch 'preview #t))
        (cons 'model-override (dispatch 'model-override #f))
        (cons 'status (dispatch 'status #f))
        (cons 'set-editor-text (dispatch 'set-editor-text #f))
        (cons 'widget widget-dispatch)
        (cons 'custom custom-dispatch)
      ) ;list
    ) ;define*

    (define (%flash-ui-error! app tag args)
      (let ((msg (string-append "Extension UI error: " (object->string (cons tag args)))))
        (pi-app-flash! app msg 5000)
      ) ;let
    ) ;define

    (define (handle-extension-ui! app key title value . rest)
      (let* ((state (%pi-app-extension-ui app))
             (reply
               (let loop
                 ((items rest))
                 (and (pair? items) (if (chan? (car items)) (car items) (loop (cdr items))))
               ) ;let
             ) ;reply
             (answers (or reply (extension-ui-state-answers state)))
             (options
               (let loop
                 ((items rest))
                 (cond ((not (pair? items)) '())
                       ((chan? (car items)) (loop (cdr items)))
                       (else (car items))
                 ) ;cond
               ) ;let
             ) ;options
            ) ;
        (cond
         ((eq? key 'set-editor-text)
          (when (string? title)
            (editor-set-text! (pi-app-editor app) title)
          ) ;when
         ) ;
         ((eq? key 'model-override)
          (let* ((model
                   (and value
                     (find
                       (lambda (m) (and (member (cons 'provider title) m) (member (cons 'id value) m)))
                       (pi-app-models app)
                     ) ;find
                   ) ;and
                 ) ;model
                 (reasoning (and model (assq 'reasoning model)))
                ) ;
            (pi-footer-set-model-override! (%pi-app-footer app)
              title
              value
              (if reasoning (cdr reasoning) (pi-app-supports-thinking? app))
            ) ;pi-footer-set-model-override!
          ) ;let*
         ) ;
         ((and (eq? key 'widget) (equal? title "plan-mode-preview"))
          (%pi-app-plan-snapshot-set! app value)
         ) ;
         ((and (eq? key 'widget) (equal? title %todos-snapshot-widget-title))
          (pi-app-sync-todos-snapshot! app value)
         ) ;
         ((and (eq? key 'status) (equal? title "review-mode"))
          (pi-app-review-sync-from-backend! app value)
         ) ;
         ((and (eq? key 'status) (equal? title "plan-mode"))
          (pi-app-plan-sync-from-backend! app value)
         ) ;
         ((memq key '(status widget))
          (let ((v (if (and (eq? key 'status) (equal? title "review-mode") (string? value))
                     (%dim-mode-status value)
                     value
                   ) ;if
                ) ;v
               ) ;
            (extension-ui-state-set! state key title v options)
          ) ;let
         ) ;
         (else
           (extension-ui-queue-install! app
             (lambda ()
               (let ((replied? #f))
                 (define (safe-reply! ch val)
                   (unless replied?
                     (set! replied? #t)
                     (extension-ui-reply! ch val)
                   ) ;unless
                 ) ;define
                 (catch #t
                   (lambda ()
                     (extension-ui-install-selector! app key title value answers options safe-reply!)
                   ) ;lambda
                   (lambda (tag . args)
                     (%flash-ui-error! app tag args)
                     (safe-reply! answers #f)
                     (extension-ui-queue-drain! app)
                   ) ;lambda
                 ) ;catch
               ) ;let
             ) ;lambda
             answers
           ) ;extension-ui-queue-install!
         ) ;else
        ) ;cond
      ) ;let*
    ) ;define

    (define %extension-component-factories '())

    (define (register-extension-component-factory! factory)
      (let ((name (extension-component-factory-name factory))
            (mk (extension-component-factory-make factory))
           ) ;
        (set! %extension-component-factories
          (cons (cons name (cons mk factory))
            (remove (lambda (p) (equal? name (car p))) %extension-component-factories)
          ) ;cons
        ) ;set!
      ) ;let
    ) ;define

    (define (%lookup-extension-component-factory name)
      (let ((pair (assoc name %extension-component-factories)))
        (and pair (cadr pair))
      ) ;let
    ) ;define

    (define (extension-component->component extcomp done)
      (let* ((render-proc (extension-component-render extcomp))
             (handle-input-proc (extension-component-handle-input extcomp))
             (cp-proc (extension-component-cursor-position extcomp))
            ) ;
        (define (render comp w)
          (render-proc w)
        ) ;define
        (define (input comp key)
          (when (procedure? handle-input-proc)
            (handle-input-proc key)
          ) ;when
          #t
        ) ;define
        (define (invalidate comp)
          (let ((inv (extension-component-invalidate extcomp)))
            (and (procedure? inv) (inv))
          ) ;let
        ) ;define
        (let ((comp (make-component :render render :handle-input input :invalidate invalidate)
              ) ;comp
             ) ;
          (component-data-set! comp (list 'extension-custom cp-proc done))
          comp
        ) ;let
      ) ;let*
    ) ;define

    (define (handle-extension-custom! app id factory-name args . rest)
      (let* ((answers
               (if (and (pair? rest) (chan? (car rest)))
                 (car rest)
                 (extension-ui-state-answers (%pi-app-extension-ui app))
               ) ;if
             ) ;answers
             (mk (%lookup-extension-component-factory factory-name))
            ) ;
        (cond ((chan-closed? answers) #f)
              ((not mk) (extension-ui-reply! answers #f))
              ((pi-app-active-selector app)
               (extension-ui-queue-install! app
                 (lambda () (%install-extension-custom! app mk args answers))
                 answers
               ) ;extension-ui-queue-install!
              ) ;
              (else (pi-app-selection-clear! app)
                (%install-extension-custom! app mk args answers)
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define
    (define (%install-extension-custom! app mk args answers)
      (define finished? #f)
      (define (done value)
        (unless finished?
          (set! finished? #t)
          (pi-app-selection-clear! app)
          (%pi-app-active-selector-set! app #f #f)
          (extension-ui-reply! answers value)
          (extension-ui-queue-drain! app)
        ) ;unless
        #t
      ) ;define
      (let ((result
              (catch #t
                (lambda ()
                  (let ((extcomp (mk args done)))
                    (if (extension-component? extcomp)
                      (list 'ok (extension-component->component extcomp done))
                      (list 'invalid extcomp)
                    ) ;if
                  ) ;let
                ) ;lambda
                (lambda (tag . err-args) (list 'error tag err-args))
              ) ;catch
            ) ;result
           ) ;
        (cond (finished? #t)
              ((eq? (car result) 'ok)
               (let ((comp (cadr result)))
                 (component-data-set! comp
                   (append (component-data comp) (list (cons 'extension-ui-reply answers)))
                 ) ;component-data-set!
                 (%pi-app-active-selector-set! app comp)
               ) ;let
              ) ;
              ((eq? (car result) 'error)
               (pi-app-flash! app
                 (string-append "Extension custom UI factory error: "
                   (object->string (cdr result))
                 ) ;string-append
                 5000
               ) ;pi-app-flash!
               (done #f)
              ) ;
              (else (pi-app-flash! app "Extension custom UI factory failed" 5000) (done #f))
        ) ;cond
      ) ;let
    ) ;define

    (define (dismiss-extension-ui-requests! app)
      (let ((sel (pi-app-active-selector app)))
        (extension-ui-queue-dismiss! app %ui-shutdown)
        (when (and (component? sel) (pair? (component-data sel)))
          (let ((entry (assq 'extension-ui-request (component-data sel))))
            (when (pair? entry)
              ((cdr entry) %ui-shutdown)
            ) ;when
          ) ;let
        ) ;when
        #t
      ) ;let
    ) ;define

    (define* (dismiss-extension-custom! app (result %ui-shutdown))
      (let* ((sel (pi-app-active-selector app)) (d (and sel (component-data sel))))
        (if (and (pair? d) (eq? (car d) 'extension-custom))
          (begin
           ((caddr d) result)
           #t
          ) ;begin
          #f
        ) ;if
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
