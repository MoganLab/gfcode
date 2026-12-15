(define-library (liii pi ai auth oauth gfcode-go-cn)
  (export %go-usable? %go-save!)
  (import (scheme base)
    (liii pi ai auth oauth refresh)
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

    (define (%go-save! dir site cred)
      (unless (equal? site (pi-oauth-site dir))
        (error "OAuth site changed")
      ) ;unless
      (%save-oauth! dir "gfcode-go-cn" cred (pi-credential-access cred) site)
    ) ;define
  ) ;begin
) ;define-library
