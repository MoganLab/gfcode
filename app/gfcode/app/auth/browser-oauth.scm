;; Shared browser login; neither UI receives credentials or callback URLs.
(define-library (gfcode app auth browser-oauth)
  (export pi-browser-oauth-login
    pi-browser-oauth-error-message
    pi-browser-oauth-headless-login
  ) ;export
  (import (scheme base)
    (scheme process-context)
    (liii pi code config model-catalog-sync)
    (liii pi ai auth oauth gfcode-go-cn)
    (only (liii os) urandom)
    (liii path)
    (liii subprocess)
    (liii sys)
    (liii time)
    (liii web-browser)
    (liii pi ai time)
    (liii pi ai auth)
    (liii pi ai config credential)
    (liii pi ai auth oauth authorization-code)
    (liii pi ai auth oauth site)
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
        port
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
    (define (manual-code manual-input! invalid! expected)
      (let ((fields (manual-input!)))
        (and fields
          (let ((result (pi-oauth-validate-manual-input (car fields)
                          (cadr fields)
                          (caddr fields)
                          expected
                        ) ;pi-oauth-validate-manual-input
                ) ;result
               ) ;
            (cond ((string? result) result)
                  (else (invalid!) #f)
            ) ;cond
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    (define (receive-code cancelled? deadline poll!)
      (let loop
        ()
        (check-active! cancelled?)
        (when (>= (pi-current-time-millis) deadline)
          (error 'oauth-timeout "Login timed out")
        ) ;when
        (or (poll!) (begin (sleep 0.05) (loop)))
      ) ;let
    ) ;define

    (define (callback-code child)
      (let ((status (process-poll child)))
        (cond ((not status) #f)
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
    ) ;define

    (define (close-listener child)
      (unless (process-poll child)
        (process-kill child)
      ) ;unless
      (process-wait child 2000)
      (process-close child)
    ) ;define

    (define (callback-uri port)
      (string-append "http://127.0.0.1:" (number->string port) "/callback")
    ) ;define

    (define (headless-redirect)
      (let ((bytes (urandom 2)))
        (callback-uri
          (+ 49152
            (* 256 (modulo (bytevector-u8-ref bytes 0) 64))
            (bytevector-u8-ref bytes 1)
          ) ;+
        ) ;callback-uri
      ) ;let
    ) ;define

    (define (authorize site redirect cancelled? receive!)
      (let ((session (at-stage 'oauth-prepare-error (pi-oauth-browser-authorization site redirect))
            ) ;session
           ) ;
        (check-active! cancelled?)
        (list (receive! (cdr (assoc 'url session)) (cdr (assoc 'state session)))
          redirect
          (cdr (assoc 'verifier session))
        ) ;list
      ) ;let
    ) ;define

    (define (sync-catalog dir sync!)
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
    ) ;define

    (define (login dir authorize! cancelled? exchange! save! timeout-ms sync! on-catalog)
      (check-active! cancelled?)
      (let* ((site (at-stage 'oauth-site-error (pi-oauth-site dir)))
             (grant (authorize! site (+ (pi-current-time-millis) timeout-ms)))
            ) ;
        (check-active! cancelled?)
        (let ((cred (apply exchange! site grant)))
          (check-active! cancelled?)
          (unless (at-stage 'oauth-save-error (save! dir site cred))
            (error 'oauth-save-error "Credential not saved")
          ) ;unless
          (on-catalog (sync-catalog dir sync!))
          #t
        ) ;let
      ) ;let*
    ) ;define

    (define*
      (pi-browser-oauth-login dir
        notify!
        cancelled?
        (open! web-browser-open)
        (exchange! pi-oauth-code-exchange)
        (save! %go-save!)
        (timeout-ms 180000)
        (sync! pi-sync-model-catalog!)
        (on-catalog (lambda (msg) #f))
      ) ;pi-browser-oauth-login
      (define (authorize! site deadline)
        (let ((child (at-stage 'oauth-spawn-error (start-listener))))
          (define (receive! url expected)
            (at-stage 'oauth-pipe-error (process-write child (string-append expected "\n")))
            (check-active! cancelled?)
            (notify! url (catch #t (lambda () (open! url)) (lambda args #f)))
            (receive-code cancelled? deadline (lambda () (callback-code child)))
          ) ;define
          (dynamic-wind (lambda () #f)
            (lambda ()
              (let ((port (at-stage 'oauth-port-error (listener-port child))))
                (authorize site (callback-uri port) cancelled? receive!)
              ) ;let
            ) ;lambda
            (lambda () (close-listener child))
          ) ;dynamic-wind
        ) ;let
      ) ;define
      (login dir authorize! cancelled? exchange! save! timeout-ms sync! on-catalog)
    ) ;define*

    (define*
      (pi-browser-oauth-headless-login dir
        notify!
        cancelled?
        manual-input!
        invalid!
        (exchange! pi-oauth-code-exchange)
        (save! %go-save!)
        (timeout-ms 180000)
        (sync! pi-sync-model-catalog!)
        (on-catalog (lambda (msg) #f))
      ) ;pi-browser-oauth-headless-login
      (define (authorize! site deadline)
        (define (receive! url expected)
          (notify! url)
          (receive-code cancelled?
            deadline
            (lambda () (manual-code manual-input! invalid! expected))
          ) ;receive-code
        ) ;define
        (authorize site
          (at-stage 'oauth-prepare-error (headless-redirect))
          cancelled?
          receive!
        ) ;authorize
      ) ;define
      (login dir authorize! cancelled? exchange! save! timeout-ms sync! on-catalog)
    ) ;define*
  ) ;begin
) ;define-library
