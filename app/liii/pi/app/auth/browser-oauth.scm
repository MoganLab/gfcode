;; Shared browser login; neither UI receives credentials or callback URLs.
(define-library (liii pi app auth browser-oauth)
  (export pi-browser-oauth-login pi-browser-oauth-error-message)
  (import (scheme base)
    (scheme process-context)
    (liii pi code config model-catalog-sync)
    (liii path)
    (liii subprocess)
    (liii sys)
    (liii time)
    (liii web-browser)
    (liii pi ai time)
    (liii pi ai auth)
    (liii pi ai config credential)
    (liii pi ai auth oauth authorization-code)
    (liii pi code config oauth-site)
  ) ;import
  (begin
    ;; Only render known diagnostics, never exception text: it can contain
    ;; the authorization URL, a code, or the token endpoint's response body.
    (define (pi-browser-oauth-error-message tag details)
      (string-append "Browser login: "
        (case tag
         ((oauth-site-error) "invalid or missing baseUrl in models/gfcode-go-cn.json.")
         ((oauth-spawn-error) "could not start the local callback listener process.")
         ((oauth-port-error)
          "the callback listener did not report a valid port on 127.0.0.1."
         ) ;
         ((oauth-prepare-error) "could not prepare the authorization URL.")
         ((oauth-pipe-error)
          "could not initialize the callback listener over its input pipe."
         ) ;
         ((oauth-callback-error)
          "the local listener stopped before returning an authorization code."
         ) ;
         ((oauth-denied) "the provider returned an authorization error to the callback.")
         ((oauth-timeout) "timed out waiting for the browser callback on 127.0.0.1.")
         ((oauth-cancelled) "cancelled.")
         ((oauth-transport-error)
          "could not reach the token endpoint to exchange the authorization code."
         ) ;
         ((oauth-http-error)
          (let ((status (and (pair? details) (pair? (cdr details)) (cadr details))))
            (if (and (integer? status) (<= 100 status 599))
              (string-append "token endpoint returned HTTP " (number->string status) ".")
              "token endpoint rejected the authorization code."
            ) ;if
          ) ;let
         ) ;
         ((oauth-response-error)
          "token endpoint returned an invalid credential response."
         ) ;
         ((oauth-save-error)
          "could not save the OAuth credential; check config directory permissions."
         ) ;
         (else "unexpected internal error during browser login.")
        ) ;case
      ) ;string-append
    ) ;define
    (define-syntax at-stage
      (syntax-rules ()
        ((_ tag expr)
         (catch #t
           (lambda () expr)
           (lambda args (error tag "Browser login stage failed"))
         ) ;catch
        ) ;
      ) ;syntax-rules
    ) ;define-syntax
    (define (listener-port child)
      (let* ((line (process-read-line child))
             (port (and (string? line) (string->number line)))
            ) ;
        (unless (and (integer? port) (exact? port) (<= 1 port 65535))
          (error 'oauth-port-error "Missing listener port")
        ) ;unless
        (number->string port)
      ) ;let*
    ) ;define
    (define (check-active! cancelled?)
      (when (cancelled?)
        (error 'oauth-cancelled "Login cancelled")
      ) ;when
    ) ;define
    (define listener-script
      (path->string
        (path-join (path-parent (path (library-file))) "loopback.scm")
      ) ;path->string
    ) ;define
    (define (listener-env)
      ;; :env replaces the child environment. Windows needs SystemRoot to
      ;; initialize networking; don't pass unrelated credentials to the helper.
      (let ((workers '(("GOLDFISH_GO_WORKERS" . "2")))
            (root (get-environment-variable "SystemRoot"))
           ) ;
        (if root (cons (cons "SystemRoot" root) workers) workers)
      ) ;let
    ) ;define
    (define (start-listener)
      ;; One network worker and one independent watchdog, even on a single CPU.
      (process-spawn (list (executable) listener-script)
        :env    (listener-env)
        :stdin  'pipe
        :stdout 'pipe
        :stderr 'discard
      ) ;process-spawn
    ) ;define
    (define (receive-code child cancelled? deadline)
      (let loop
        ()
        (check-active! cancelled?)
        (when (>= (pi-current-time-millis) deadline)
          (error 'oauth-timeout "Login timed out")
        ) ;when
        (let ((status (process-poll child)))
          (cond ((not status) (sleep 0.05) (loop))
                ((zero? status)
                 (let ((code (process-read-line child)))
                   (unless (and (string? code) (> (string-length code) 0))
                     (error 'oauth-callback-error "Missing authorization code")
                   ) ;unless
                   code
                 ) ;let
                ) ;
                ((= status 3) (error 'oauth-denied "Authorization error"))
                (else (error 'oauth-callback-error "No authorization received"))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define
    (define (close-listener child)
      (unless (process-poll child)
        (process-kill child)
      ) ;unless
      (process-wait child 2000)
      (process-close child)
    ) ;define
    (define (store! dir site cred)
      (pi-save-auth-oauth! "gfcode-go-cn"
        (pi-credential-access cred)
        (pi-credential-refresh cred)
        (pi-credential-expires cred)
        site
        dir
      ) ;pi-save-auth-oauth!
    ) ;define
    (define*
      (pi-browser-oauth-login dir
        notify!
        cancelled?
        (open! web-browser-open)
        (exchange! pi-oauth-code-exchange)
        (save! store!)
        (timeout-ms 180000)
        (sync! pi-sync-model-catalog!)
        (on-catalog (lambda (msg) #f))
      ) ;pi-browser-oauth-login
      (let* ((site (at-stage 'oauth-site-error (pi-oauth-site dir)))
             (deadline (+ (pi-current-time-millis) timeout-ms))
             (child (at-stage 'oauth-spawn-error (start-listener)))
            ) ;
        (dynamic-wind (lambda () #f)
          (lambda ()
            (let* ((port (at-stage 'oauth-port-error (listener-port child)))
                   (redirect (string-append "http://127.0.0.1:" port "/callback"))
                   (session (at-stage 'oauth-prepare-error (pi-oauth-browser-authorization site redirect))
                   ) ;session
                   (url (cdr (assoc 'url session)))
                  ) ;
              (at-stage 'oauth-pipe-error
                (process-write child (string-append (cdr (assoc 'state session)) "\n"))
              ) ;at-stage
              (check-active! cancelled?)
              (let ((opened (catch #t (lambda () (open! url)) (lambda args #f))))
                (notify! url opened)
              ) ;let
              (let* ((code (receive-code child cancelled? deadline))
                     (cred (exchange! site code redirect (cdr (assoc 'verifier session))))
                    ) ;
                (check-active! cancelled?)
                (unless (at-stage 'oauth-save-error (save! dir site cred))
                  (error 'oauth-save-error "Credential not saved")
                ) ;unless
                (on-catalog
                  (catch #t
                    (lambda ()
                      (let ((report (sync! dir '())))
                        (if (cdr (assoc 'failed report))
                          "Model catalog partly updated; retry sync"
                          "Model catalog synchronized"
                        ) ;if
                      ) ;let
                    ) ;lambda
                    (lambda (tag details)
                      (if (eq? tag 'catalog-error)
                        (car details)
                        "Model catalog not synchronized; retry sync"
                      ) ;if
                    ) ;lambda
                  ) ;catch
                ) ;on-catalog
                #t
              ) ;let*
            ) ;let*
          ) ;lambda
          (lambda () (close-listener child))
        ) ;dynamic-wind
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
