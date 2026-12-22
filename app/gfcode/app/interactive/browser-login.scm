(define-library (gfcode app interactive browser-login)
  (export %show-browser-login! %browser-login-worker %browser-login-event!
    %show-headless-login! %headless-login-worker %headless-login-event!
  ) ;export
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
    (gfcode app interactive headless-login)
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
                 (lambda (tag details)
                   (case tag
                    ((oauth-spawn-error oauth-port-error oauth-pipe-error) 'fallback)
                    (else (pi-browser-oauth-error-message tag details))
                   ) ;case
                 ) ;lambda
               ) ;catch
             ) ;result
            ) ;
        (if (eq? result 'fallback)
          (chan-send! events (list 'browser_login id 'fallback dir) 1000)
          (chan-send! events (list 'browser_login id 'done result) 1000)
        ) ;if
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

    (define (%headless-login-worker id dir events input links)
      (define synced? #f)
      (define (send! kind . args)
        (chan-send! events (append (list 'headless_login id kind) args) 1000)
      ) ;define
      (define (sync! dir cfg)
        (let ((report (pi-sync-model-catalog! dir cfg)))
          (set! synced? (not (cdr (assoc 'failed report))))
          report
        ) ;let
      ) ;define
      (define (login!)
        (pi-browser-oauth-headless-login dir
          (lambda (url) (chan-send! links url 1000) (send! 'waiting))
          (lambda () (chan-closed? input))
          (lambda () (let ((msg (chan-try-recv! input))) (and (pair? msg) msg)))
          (lambda () (send! 'invalid))
          :sync!      sync!
          :on-catalog (lambda (msg) (send! 'catalog dir msg synced?))
        ) ;pi-browser-oauth-headless-login
      ) ;define
      (let ((result
              (catch #t
                login!
                (lambda (tag details)
                  (string-append (if (eq? tag 'oauth-timeout)
                                   "等待手动授权结果超时。"
                                   (pi-browser-oauth-error-message tag details)
                                 ) ;if
                    " 请重新发起登录。"
                  ) ;string-append
                ) ;lambda
              ) ;catch
            ) ;result
           ) ;
        (chan-close! input)
        (chan-close! links)
        (send! 'done result)
      ) ;let
    ) ;define

    (define (%show-headless-login! app dir close!)
      (let* ((id (uuid4))
             (input (make-chan 1))
             (links (make-chan 1))
             (view
               (make-headless-login id
                 (lambda () (chan-try-recv! links))
                 (lambda fields
                   (catch #t (lambda () (chan-try-send! input fields)) (lambda args #f))
                 ) ;lambda
                 close!
                 (lambda ()
                   (chan-close! input)
                   (chan-close! links)
                   (pi-app-selection-clear! app)
                 ) ;lambda
                 (lambda (url)
                   (clipboard-copy! (pi-app-term app) url)
                   (pi-app-flash! app "Link copied")
                 ) ;lambda
               ) ;make-headless-login
             ) ;view
            ) ;
        (pi-app-selection-clear! app)
        (editor-set-focused! (pi-app-editor app) #f)
        (%pi-app-active-selector-set! app view)
        (go (%headless-login-worker id dir (pi-app-event-chan app) input links))
        (pi-app-render! app)
      ) ;let*
    ) ;define

    (define (login-result! app ev)
      (case (caddr ev)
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
    ) ;define

    (define (%browser-login-event! app ev close!)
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
                ((fallback)
                 (pi-app-flash! app
                   "本地回调启动失败，已切换为手动授权。"
                   3500
                 ) ;pi-app-flash!
                 (%show-headless-login! app (list-ref ev 3) close!)
                ) ;
                ((waiting)
                 ((browser-login-state-on-url state) (list-ref ev 3) (list-ref ev 4))
                 (pi-app-render! app)
                ) ;
                (else (login-result! app ev) (pi-app-render! app))
          ) ;case
        ) ;when
      ) ;let*
    ) ;define

    (define (%headless-login-event! app ev)
      (let ((view (pi-app-active-selector app)))
        (when (and (headless-login? view) (equal? (headless-login-id view) (cadr ev)))
          (case (caddr ev)
                ((waiting) (headless-login-ready! view))
                ((invalid) (headless-login-invalid! view))
                (else (login-result! app ev))
          ) ;case
          (pi-app-render! app)
        ) ;when
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
