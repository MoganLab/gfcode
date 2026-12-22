;; Browser substitute and virtual TUI client, launched by the E2E driver.
(import (liii http)
  (liii sys)
  (liii go)
  (liii pi code cli args)
  (gfcode app interactive worker)
  (liii string)
  (liii os)
  (liii time)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-login)
  (gfcode app interactive headless-login)
  (gfcode app auth browser-oauth)
  (liii json)
  (liii net)
  (liii uri record)
  (liii pi ai auth)
  (liii pi ai config runtime)
  (liii pi code config oauth-hook)
  (liii path)
) ;import

(define (wait-for! app ready?)
  (let loop
    ((n 240))
    (pi-app-poll-events! app)
    (cond ((ready?) #t)
          ((zero? n) (error "OAuth event timeout"))
          (else (sleep 0.05) (loop (- n 1)))
    ) ;cond
  ) ;let
) ;define

(define (url-field url key)
  (let* ((query (cadr (string-split url "?")))
         (pairs (map (lambda (s) (string-split s "=")) (string-split query "&")))
        ) ;
    (uri-decode (cadr (assoc key pairs)))
  ) ;let*
) ;define

(define (closed? url)
  (let ((addr (caddr (string-split (url-field url "redirect_uri") "/"))))
    (catch 'net-error
      (lambda () (net-conn-close (net-dial 'tcp addr)) #f)
      (lambda args #t)
    ) ;catch
  ) ;let
) ;define

(define (timeout! dir)
  (let ((url #f))
    (unless
      (and
        (catch 'oauth-timeout
          (lambda ()
            (pi-browser-oauth-headless-login dir
              (lambda (u) (set! url u))
              (lambda () #f)
              (lambda () #f)
              (lambda () #f)
              :timeout-ms 300
            ) ;pi-browser-oauth-headless-login
            #f
          ) ;lambda
          (lambda args #t)
        ) ;catch
        url
        (closed? url)
      ) ;and
      (error "listener still active after timeout")
    ) ;unless
  ) ;let
) ;define

(define (headless! app action)
  (define view (pi-app-active-selector app))
  (define dir (getenv "GF_CONFIG_DIR"))
  (define (key! key)
    (pi-app-handle-input! app key)
  ) ;define
  (define (paste! text)
    (key! (string-append "\x1b;[200~" text "\x1b;[201~"))
  ) ;define
  (define (render)
    (string-join (component-render view 90) "")
  ) ;define
  (define (retry!)
    (key! 'enter)
    (wait-for! app (lambda () (string-contains? (render) "重新填写")))
    (when (or (path-exists? (path-join dir "count"))
            (path-exists? (path-join dir "catalog-count"))
          ) ;or
      (error "unexpected token or catalog request")
    ) ;when
  ) ;define
  (unless (headless-login? view)
    (error "wrong login method")
  ) ;unless
  (wait-for! app (lambda () (headless-login-url view)))
  (let* ((url (headless-login-url view))
         (page (string->json ((http-get url :timeout 3) 'text)))
         (receipt (json-ref page "receipt"))
         (code (json-ref page "code"))
         (state (json-ref page "state"))
        ) ;
    (unless (and (closed? url)
              (string-contains? (render) url)
              (equal? state (url-field url "state"))
            ) ;and
      (error "expected a complete authorization link without a running callback")
    ) ;unless
    (cond
     ((equal? action "headless-receipt")
      (paste! (substring receipt 0 (- (string-length receipt) 3)))
      (retry!)
      (key! 'tab)
      (paste! code)
      (key! 'enter)
      (unless (string-contains? (render) "同时填写")
        (error "accepted incomplete input")
      ) ;unless
      (key! 'tab)
      (paste! "wrong-state")
      (retry!)
      (paste! receipt)
      (key! 'tab)
      (paste! "conflicting-code")
      (key! 'tab)
      (paste! state)
      (retry!)
      (paste! receipt)
     ) ;
     ((equal? action "headless-fields")
      (key! 'tab)
      (paste! code)
      (key! 'tab)
      (paste! state)
     ) ;
     (else (paste! receipt))
    ) ;cond
    (when (or (string-contains? (render) receipt) (string-contains? (render) code))
      (error "visible authorization input")
    ) ;when
    (if (equal? action "headless-cancel")
      (key! 'escape)
      (begin
        (key! 'enter)
        (key! 'enter)
      ) ;begin
    ) ;if
    (wait-for! app (lambda () (not (pi-app-active-selector app))))
    (wait-for! app (lambda () (closed? url)))
    (let ((chat (string-join (pi-app-transcript-lines app) "\n")))
      (when
        (or (string-contains? chat code)
          (string-contains? chat state)
          (string-contains? chat receipt)
          (string-contains? chat "fixture-access-")
          (string-contains? chat "fixture-refresh")
          (string-contains? chat "invalid_grant")
          (not (null? (editor-history-list (pi-app-editor app))))
          (not (string-null? (editor-text (pi-app-editor app))))
        ) ;or
        (error "login data outside private form")
      ) ;when
      (when (and (equal? action "headless-rejected")
              (not (string-contains? chat "重新发起登录"))
            ) ;and
        (error "missing retry guidance")
      ) ;when
    ) ;let
  ) ;let*
) ;define

(define (open-link! url)
  (let ((dir (getenv "GF_CONFIG_DIR")))
    (if (and dir (path-exists? (path-join dir "headless")))
      (path-write-text (path-join dir "opened") "1")
      (http-ok? (http-get url :timeout 5))
    ) ;if
  ) ;let
) ;define

(define action (car (reverse (argv))))
(cond ((string-starts? action "http://127.0.0.1:") (open-link! action))
      ((equal? action "headless-timeout") (timeout! (getenv "GF_CONFIG_DIR")))
      ((member action '("waiter-a" "waiter-b"))
       (let* ((dir (getenv "GF_CONFIG_DIR"))
              (cfg
                (pi-sync-oauth-refresh-hook `((provider . "gfcode-go-cn")
                                              (config-dir . ,dir)))
              ) ;cfg
             ) ;
         (path-write-text (path-join dir action) "ready")
         (let loop
           ((n 200))
           (cond
            ((path-exists? (path-join dir "go"))
             (unless (equal? ((pi-cfg-ref cfg 'request-oauth-key) cfg) "fixture-access-1")
               (error "unexpected key")
             ) ;unless
            ) ;
            ((zero? n) (error "waiter timed out"))
            (else (sleep 0.05) (loop (- n 1)))
           ) ;cond
         ) ;let
       ) ;let*
      ) ;
      ((equal? action "read")
       (unless
         (equal? (pi-resolve-provider-key "gfcode-go-cn"
                   (pi-load-auth (getenv "GF_CONFIG_DIR"))
                   '()
                   (getenv "GF_CONFIG_DIR")
                 ) ;pi-resolve-provider-key
           "fixture-access-2"
         ) ;equal?
         (error "TUI credential not readable")
       ) ;unless
      ) ;
      ((member action '("reload" "manual"))
       (let* ((dir (getenv "GF_CONFIG_DIR"))
              (events (make-chan 4))
              (cfg (list (cons 'config-dir dir)))
              (parsed (parse-pi-args '()))
             ) ;
         (define (job x)
           (pi-worker-handle-job x parsed cfg (vector #f) events #f)
           (chan-try-recv! events #f)
         ) ;define
         (if (equal? action "reload")
           (unless (equal? (job (list 'reload_models dir)) (list 'models_updated dir))
             (error "reload failed")
           ) ;unless
           (begin
             (unless (equal? (job (list 'catalog_probe dir "gfcode-go-cn" 'oauth "test"))
                       '(catalog_ready "gfcode-go-cn" oauth "test")
                     ) ;equal?
               (error "probe failed")
             ) ;unless
             (unless (equal? (job (list 'catalog_sync dir "gfcode-go-cn" 'oauth "sync"))
                       (list 'catalog_done
                         dir
                         "Model catalog synchronized"
                         "gfcode-go-cn"
                         'oauth
                         "sync"
                       ) ;list
                     ) ;equal?
               (error "manual sync failed")
             ) ;unless
           ) ;begin
         ) ;if
       ) ;let*
      ) ;
      ((or (equal? action "tui") (string-starts? action "headless-"))
       (let ((app (make-pi-app
                    :terminal     (make-virtual-terminal :width 90 :height 24)
                    :handler      (lambda args #t)
                    :bash-handler (lambda args #t)
                    :provider     "gfcode-go-cn"
                    :model        "unchanged"
                  ) ;make-pi-app
             ) ;app
            ) ;
         (define (handle! kind)
           (let ((job (chan-try-recv! (pi-app-jobs-chan app) #f)))
             (unless (and (pair? job) (eq? (car job) kind))
               (error "missing login job" kind)
             ) ;unless
             (pi-worker-handle-job job
               (parse-pi-args '())
               (list (cons 'config-dir (getenv "GF_CONFIG_DIR")))
               (vector #f)
               (pi-app-event-chan app)
               #f
             ) ;pi-worker-handle-job
             (pi-app-poll-events! app)
           ) ;let
         ) ;define
         (pi-app-submit-login! app "/login")
         (when
           (and (equal? action "tui")
             (not
               (string-contains? (string-join (component-render (pi-app-active-selector app) 90) "\n")
                 "✓ configured"
               ) ;string-contains?
             ) ;not
           ) ;and
           (error "missing CLI credential")
         ) ;when
         (pi-app-handle-input! app 'enter)
         (handle! 'catalog_probe)
         (when (and (string-starts? action "headless-")
                 (not (equal? action "headless-fallback"))
               ) ;and
           (pi-app-handle-input! app 'down)
         ) ;when
         (pi-app-handle-input! app 'enter)
         (when (equal? action "headless-fallback")
           (wait-for! app (lambda () (headless-login? (pi-app-active-selector app))))
         ) ;when
         (if (equal? action "tui")
           (wait-for! app (lambda () (not (pi-app-active-selector app))))
           (headless! app action)
         ) ;if
         (if (member action '("headless-rejected" "headless-cancel"))
           (when (chan-try-recv! (pi-app-jobs-chan app))
             (error "unexpected reload")
           ) ;when
           (begin
             (handle! 'reload_models)
             (unless (and (equal? (pi-app-provider app) "gfcode-go-cn")
                       (equal? (pi-app-model app) "fixture/id")
                     ) ;and
               (error "browser login did not select the synced model")
             ) ;unless
           ) ;begin
         ) ;if
       ) ;let
      ) ;
      (else (error "unexpected test mode"))
) ;cond
