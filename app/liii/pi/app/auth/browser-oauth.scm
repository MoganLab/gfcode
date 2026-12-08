;; Shared browser login; neither UI receives credentials or callback URLs.
(define-library (liii pi app auth browser-oauth)
  (export pi-browser-oauth-login)
  (import (scheme base)
    (scheme process-context)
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
                ((zero? status) (process-read-line child))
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
    (define* (pi-browser-oauth-login dir
               notify!
               cancelled?
               (open! web-browser-open)
               (exchange! pi-oauth-code-exchange)
               (save! store!)
               (timeout-ms 180000)
             ) ;pi-browser-oauth-login
      (let* ((site (pi-oauth-site dir))
             (deadline (+ (pi-current-time-millis) timeout-ms))
             (child (start-listener))
            ) ;
        (dynamic-wind (lambda () #f)
          (lambda ()
            (let* ((port (process-read-line child))
                   (redirect (string-append "http://127.0.0.1:" port "/callback"))
                   (session (pi-oauth-browser-authorization site redirect))
                   (url (cdr (assoc 'url session)))
                  ) ;
              (process-write child (string-append (cdr (assoc 'state session)) "\n"))
              (check-active! cancelled?)
              (let ((opened (catch #t (lambda () (open! url)) (lambda args #f))))
                (notify! url opened)
              ) ;let
              (let* ((code (receive-code child cancelled? deadline))
                     (cred (exchange! site code redirect (cdr (assoc 'verifier session))))
                    ) ;
                (check-active! cancelled?)
                (unless (save! dir site cred)
                  (error 'oauth-save-error "Credential not saved")
                ) ;unless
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
