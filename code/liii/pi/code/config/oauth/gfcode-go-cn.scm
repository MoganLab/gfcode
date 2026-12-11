(define-library (liii pi code config oauth gfcode-go-cn)
  (export %go-usable? %go-login-message %go-save!)
  (import (scheme base)
    (liii pi code config oauth oauth-public credential)
    (liii pi ai auth oauth store)
    (liii pi ai config runtime)
    (liii pi ai config credential)
    (liii pi ai auth oauth site)
  ) ;import
  (begin
    (define (%go-usable? cred dir)
      (and cred
        (or (not (equal? (pi-credential-provider cred) "gfcode-go-cn"))
          (equal? (pi-credential-region cred) (pi-oauth-site dir))
        ) ;or
      ) ;and
    ) ;define

    ;; Preflight is local; only the request hook consumes a refresh token.
    (define (%go-save! dir site cred)
      (unless (equal? site (pi-oauth-site dir))
        (error "OAuth site changed")
      ) ;unless
      (%save-oauth! dir "gfcode-go-cn" cred (pi-credential-access cred) site)
    ) ;define
    (define (%go-login-message cfg dir)
      (let* ((store (pi-cfg-ref cfg 'oauth-store))
             (cred (and store (pi-oauth-store-ref store "gfcode-go-cn")))
            ) ;
        (cond ((not cred)
               "No OAuth credentials for gfcode-go-cn. Use /login to sign in with OAuth."
              ) ;
              ((not (%go-usable? cred dir))
               "OAuth login for gfcode-go-cn does not match the current site. Use /login to sign in again with OAuth."
              ) ;
              ((procedure? (pi-cfg-ref cfg 'request-oauth-key)) #f)
              (else "OAuth is not available for gfcode-go-cn. Use /login to sign in again with OAuth."
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
