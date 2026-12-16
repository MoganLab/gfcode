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
  (liii pi ai auth)
  (liii pi ai config runtime)
  (liii pi code config oauth-hook)
  (liii path)
) ;import

(define action (car (reverse (argv))))
(cond ((string-starts? action "http://127.0.0.1:")
       (http-ok? (http-get action :timeout 5))
      ) ;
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
      ((equal? action "tui")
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
         (unless
           (string-contains? (string-join (component-render (pi-app-active-selector app) 90) "\n")
             "✓ configured"
           ) ;string-contains?
           (error "missing CLI credential")
         ) ;unless
         (component-handle-input (pi-app-active-selector app) 'enter)
         (handle! 'catalog_probe)
         (component-handle-input (pi-app-active-selector app) 'enter)
         (let loop
           ((n 0))
           (when (and (< n 200) (pi-app-active-selector app))
             (pi-app-poll-events! app)
             (sleep 0.05)
             (loop (+ n 1))
           ) ;when
         ) ;let
         (when (pi-app-active-selector app)
           (error "worker timeout")
         ) ;when
         (handle! 'reload_models)
         (unless (and (equal? (pi-app-provider app) "gfcode-go-cn")
                   (equal? (pi-app-model app) "fixture/id")
                 ) ;and
           (error "browser login did not select the synced model")
         ) ;unless
       ) ;let
      ) ;
      (else (error "unexpected test mode"))
) ;cond
