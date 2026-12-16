(define-library (gfcode app interactive browser-login)
  (export %show-browser-login! %browser-login-worker %browser-login-event!)
  (import (scheme base)
    (liii go)
    (liii uuid)
    (liii tui)
    (liii tui component)
    (liii tui mouse)
    (liii tui clipboard)
    (gfcode app interactive app-mouse)
    (only (gfcode app interactive views theme) %fg-title %fg-accent %ansi-reset)
    (liii web-browser)
    (gfcode app auth browser-oauth)
    (liii pi code config model-catalog-sync)
    (gfcode app interactive state)
    (gfcode app interactive render)
    (gfcode app interactive views)
  ) ;import
  (begin
    (define (%browser-login-worker id dir events cancel)
      (let* ((synced? #f)
             (result
               (catch #t
                 (lambda ()
                   (pi-browser-oauth-login dir
                     (lambda (url opened?)
                       (chan-send! events (list 'browser_login id 'waiting url opened?))
                     ) ;lambda
                     (lambda () (chan-closed? cancel))
                     :sync!
                     (lambda (dir cfg)
                       (let ((report (pi-sync-model-catalog! dir cfg)))
                         (set! synced? (not (cdr (assoc 'failed report))))
                         report
                       ) ;let
                     ) ;lambda
                     :on-catalog
                     (lambda (msg)
                       (chan-send! events (list 'browser_login id 'catalog dir msg synced?))
                     ) ;lambda
                   ) ;pi-browser-oauth-login
                 ) ;lambda
                 pi-browser-oauth-error-message
               ) ;catch
             ) ;result
            ) ;
        (chan-send! events (list 'browser_login id 'done result) 1000)
      ) ;let*
    ) ;define
    (define (retry-open url)
      (catch #t (lambda () (web-browser-open url)) (lambda args #f))
    ) ;define
    (define (login-lines width url manual?)
      (append (list (string-append %fg-title "Browser sign-in" %ansi-reset "  ·  gfcode-go-cn")
                ""
              ) ;list
        (if url
          (append (wrap-text (if manual?
                               "Browser did not open. Paste this link into your browser:"
                               "Complete sign-in in your browser. No window? Open this link:"
                             ) ;if
                    width
                  ) ;wrap-text
            (list url "")
            (wrap-text (string-append %fg-accent "C: copy link" %ansi-reset
                         "   Enter: reopen   Esc: cancel"
                       ) ;string-append
              width
            ) ;wrap-text
          ) ;append
          (list "Starting the local callback listener…" "" "Esc: cancel")
        ) ;if
      ) ;append
    ) ;define
    (define (%show-browser-login! app dir close!)
      (let* ((id (uuid4))
             (cancel (make-chan))
             (url #f)
             (manual? #f)
             (view
               (make-component
                 :render (lambda (comp width) (login-lines width url manual?))
                 :handle-input
                 (lambda (comp key)
                   (cond ((mouse-event? key) (pi-app-handle-selection-mouse! app key))
                         ((member key '("c" "C"))
                          (when url
                            (clipboard-copy! (pi-app-term app) url)
                            (pi-app-flash! app "Link copied")
                          ) ;when
                          #t
                         ) ;
                         ((memq key '(escape ctrl-c)) (close!) #t)
                         ((eq? key 'enter)
                          (when url
                            (set! manual? (not (retry-open url)))
                            (pi-app-render! app)
                          ) ;when
                          #t
                         ) ;
                         (else #f)
                   ) ;cond
                 ) ;lambda
               ) ;make-component
             ) ;view
            ) ;
        (component-data-set! view
          (list 'browser-login
            (%make-browser-login-state id
              (lambda () (pi-app-selection-clear! app) (chan-close! cancel))
              (lambda (link opened?) (set! url link) (set! manual? (not opened?)))
            ) ;%make-browser-login-state
          ) ;list
        ) ;component-data-set!
        (pi-app-selection-clear! app)
        (editor-set-focused! (pi-app-editor app) #f)
        (%pi-app-active-selector-set! app view)
        (go (%browser-login-worker id dir (pi-app-event-chan app) cancel))
        (pi-app-render! app)
      ) ;let*
    ) ;define
    (define (%browser-login-event! app ev)
      (let* ((view (pi-app-active-selector app))
             (data (and view (component-data view)))
             (state (and (pair? data)
                      (eq? 'browser-login (car data))
                      (browser-login-state? (cadr data))
                      (cadr data)
                    ) ;and
             ) ;state
            ) ;
        (when (and state (equal? (browser-login-state-id state) (cadr ev)))
          (case (caddr ev)
                ((waiting) ((browser-login-state-on-url state) (list-ref ev 3) (list-ref ev 4)))
                ;; 在主线程核对本轮登录仍然有效后才触发重载。
                ((catalog)
                 (let ((dir (list-ref ev 3)) (msg (list-ref ev 4)))
                   (chan-send! (pi-app-event-chan app)
                     (if (list-ref ev 5)
                       (list 'catalog_done dir msg "gfcode-go-cn" 'login)
                       (list 'catalog_done dir msg "gfcode-go-cn")
                     ) ;if
                     1000
                   ) ;chan-send!
                 ) ;let
                ) ;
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
