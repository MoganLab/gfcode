;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi app auth browser-oauth)
  (import (scheme base)
    (liii pi ai auth)
    (liii pi ai auth oauth authorization-code)
    (liii pi code config oauth-site)
    (liii pi ai config credential)
    (liii pi ai time)
  ) ;import
  (export pi-browser-oauth-login)
  (begin
    ;; Lifecycle hooks are injected so CLI/TUI can supply browser, loopback and cancellation.
    ;; listener : (lambda (state verifier) -> (values code redirect-uri cleanup!))
    ;; open! : (lambda (url) ...), save! : (lambda (credential) ...)
    (define (pi-browser-oauth-login config-dir open! listener save!)
      (let* ((site (pi-oauth-site config-dir))
             (session (pi-oauth-browser-authorization site ""))
             (url (cdr (assoc 'url session)))
             (state (cdr (assoc 'state session)))
             (verifier (cdr (assoc 'verifier session)))
             (callback (call-with-values (lambda () (listener state verifier)) list))
             (code (car callback))
             (redirect-uri (cadr callback))
             (cleanup! (caddr callback))
            ) ;
        (dynamic-wind (lambda () (open! url))
          (lambda ()
            (let ((credential (pi-oauth-code-exchange site code redirect-uri verifier)))
              (save! credential)
              credential
            ) ;let
          ) ;lambda
          cleanup!
        ) ;dynamic-wind
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
