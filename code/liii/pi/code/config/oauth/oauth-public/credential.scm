(define-library (liii pi code config oauth oauth-public credential)
  (export %store-for-config %persist-refresh! %save-oauth!)
  (import (scheme base)
    (liii pi ai config runtime)
    (liii pi ai auth oauth store)
    (liii pi ai auth oauth resolve)
    (liii pi ai config credential)
    (liii pi ai auth)
  ) ;import
  (begin
    (define (%store-for-config cfg captured-env captured-dir)
      (or (pi-cfg-ref cfg 'oauth-store #f)
        (pi-make-oauth-store (if (pair? captured-env)
                               (pi-load-auth captured-dir captured-env)
                               (pi-load-auth captured-dir)
                             ) ;if
        ) ;pi-make-oauth-store
      ) ;or
    ) ;define

    (define (%save-oauth! dir provider cred access region)
      (pi-save-auth-oauth! provider
        access
        (pi-credential-refresh cred)
        (pi-credential-expires cred)
        region
        dir
      ) ;pi-save-auth-oauth!
    ) ;define
    (define (%persist-refresh! captured-dir new-cred persist-access?)
      (let* ((dir captured-dir)
             (provider (pi-credential-provider new-cred))
             (disk-cred (pi-find-oauth-credential provider (pi-load-auth dir)))
             (disk-access (if persist-access?
                            (pi-credential-access new-cred)
                            (if disk-cred (pi-credential-access disk-cred) (pi-credential-access new-cred))
                          ) ;if
             ) ;disk-access
            ) ;
        (%save-oauth! dir provider new-cred disk-access (pi-credential-region new-cred))
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
