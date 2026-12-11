;; Browser substitute and virtual TUI client, launched by the E2E driver.
(import (liii http)
  (liii sys)
  (liii go)
  (liii pi code cli args)
  (liii pi app interactive worker)
  (liii string)
  (liii os)
  (liii time)
  (liii tui)
  (liii pi app interactive app)
  (liii pi app interactive state)
  (liii pi app interactive app-login)
  (liii pi ai auth)
) ;import

(define action (car (reverse (argv))))
(cond ((string-starts? action "http://127.0.0.1:")
       (http-ok? (http-get action :timeout 5))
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
      ((equal? action "manual")
       (let* ((dir (getenv "GF_CONFIG_DIR"))
              (events (make-chan 4))
              (cfg (list (cons 'config-dir dir)))
              (parsed (parse-pi-args '()))
             ) ;
         (define (job x)
           (pi-worker-handle-job x parsed cfg (vector #f) events #f)
           (chan-try-recv! events #f)
         ) ;define
         (unless (equal? (job (list 'catalog_probe dir "test")) '(catalog_ready "test"))
           (error "probe failed")
         ) ;unless
         (unless (equal? (job (list 'catalog_sync dir))
                   (list 'catalog_done dir "Model catalog synchronized")
                 ) ;equal?
           (error "manual sync failed")
         ) ;unless
       ) ;let*
      ) ;
      ((equal? action "tui")
       (let ((app (make-pi-app
                    :terminal (make-virtual-terminal :width 90 :height 24)
                    :handler  (lambda args #t)
                    :provider "gfcode-go-cn"
                    :model    "unchanged"
                  ) ;make-pi-app
             ) ;app
            ) ;
         (pi-app-submit-login! app "/login")
         (unless
           (string-contains? (string-join (component-render (pi-app-active-selector app) 90) "\n")
             "✓ configured"
           ) ;string-contains?
           (error "missing CLI credential")
         ) ;unless
         (component-handle-input (pi-app-active-selector app) 'enter)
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
         (unless (equal? (pi-app-model app) "unchanged")
           (error "model changed")
         ) ;unless
       ) ;let
      ) ;
      (else (error "unexpected test mode"))
) ;cond
