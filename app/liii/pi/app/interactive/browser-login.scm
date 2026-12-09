(define-library (liii pi app interactive browser-login)
  (export %show-browser-login! %browser-login-worker %browser-login-event!)
  (import (scheme base)
    (liii go)
    (liii uuid)
    (liii tui)
    (liii tui component)
    (liii web-browser)
    (liii pi app auth browser-oauth)
    (liii pi app interactive state)
    (liii pi app interactive render)
    (liii pi app interactive views)
  ) ;import
  (begin
    (define (%browser-login-worker id dir events cancel)
      (let ((result
              (catch #t
                (lambda ()
                  (pi-browser-oauth-login dir
                    (lambda (url opened?)
                      (chan-send! events (list 'browser_login id 'waiting url opened?))
                    ) ;lambda
                    (lambda () (chan-closed? cancel))
                  ) ;pi-browser-oauth-login
                ) ;lambda
                pi-browser-oauth-error-message
              ) ;catch
            ) ;result
           ) ;
        (chan-send! events (list 'browser_login id 'done result) 1000)
      ) ;let
    ) ;define
    (define (retry-open url)
      (catch #t (lambda () (web-browser-open url)) (lambda args #f))
    ) ;define
    (define (%show-browser-login! app dir close!)
      (let* ((id (uuid4))
             (cancel (make-chan))
             (url #f)
             (manual? #f)
             (view
               (make-component
                 :render
                 (lambda (comp width)
                   (cond ((not url)
                          '("Preparing browser login and starting the local callback listener…"
                            "Esc to cancel")
                         ) ;
                         (else (list (if manual?
                                       "Browser launcher failed. Open the login page manually:"
                                       "Browser launcher started. If no window appears, open:"
                                     ) ;if
                                 url
                                 "Enter to retry · Esc to cancel"
                               ) ;list
                         ) ;else
                   ) ;cond
                 ) ;lambda
                 :handle-input
                 (lambda (comp key)
                   (case key
                    ((escape ctrl-c) (close!) #t)
                    ((enter)
                     (when url
                       (set! manual? (not (retry-open url)))
                       (pi-app-render! app)
                     ) ;when
                     #t
                    ) ;
                    (else #f)
                   ) ;case
                 ) ;lambda
               ) ;make-component
             ) ;view
            ) ;
        (component-data-set! view
          (list 'browser-login
            id
            (lambda () (chan-close! cancel))
            (lambda (link opened?) (set! url link) (set! manual? (not opened?)))
          ) ;list
        ) ;component-data-set!
        (editor-set-focused! (pi-app-editor app) #f)
        (%pi-app-active-selector-set! app view)
        (go (%browser-login-worker id dir (pi-app-event-chan app) cancel))
        (pi-app-render! app)
      ) ;let*
    ) ;define
    (define (%browser-login-event! app ev)
      (let* ((view (pi-app-active-selector app)) (data (and view (component-data view))))
        (when (and (pair? data)
                (eq? 'browser-login (car data))
                (equal? (cadr data) (cadr ev))
              ) ;and
          (case (caddr ev)
                ((waiting) ((list-ref data 3) (list-ref ev 3) (list-ref ev 4)))
                ((done)
                 (%pi-app-active-selector-set! app #f)
                 (editor-set-focused! (pi-app-editor app) #t)
                 (container-add! (%pi-app-chat app)
                   (make-assistant-card (if (eq? #t (list-ref ev 3))
                                          "Saved OAuth credential for gfcode-go-cn"
                                          (list-ref ev 3)
                                        ) ;if
                   ) ;make-assistant-card
                 ) ;container-add!
                 (pi-app-scroll-bottom! app)
                ) ;
          ) ;case
          (pi-app-render! app)
        ) ;when
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
