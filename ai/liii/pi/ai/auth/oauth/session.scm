(define-library (liii pi ai auth oauth session)
  (export %session-store %session-key)
  (import (scheme base)
    (liii pi ai auth)
    (liii pi ai auth oauth resolve)
    (liii pi ai auth oauth refresh)
    (liii pi ai auth oauth store)
    (liii pi ai auth oauth gfcode-go-cn)
    (liii pi ai auth oauth kimi-session)
    (liii pi ai config credential)
    (liii pi ai time)
  ) ;import
  (begin
    (define (%session-store store captured-env captured-dir)
      (or store
        (pi-make-oauth-store (if (pair? captured-env)
                               (pi-load-auth captured-dir captured-env)
                               (pi-load-auth captured-dir)
                             ) ;if
        ) ;pi-make-oauth-store
      ) ;or
    ) ;define

    (define* (rotate! store cred env dir (remove? #t))
      (%refresh! store
        cred
        env
        dir
        pi-force-refresh-oauth-credential-key
        (equal? "gfcode-go-cn" (pi-credential-provider cred))
        remove?
      ) ;%refresh!
    ) ;define*
    ;; expected binds a Kimi catalog job to the selected login. Re-read it under the lock.
    (define* (%session-key store
               provider
               env
               dir
               (notify #f)
               (rejected #f)
               (expected #f)
               (remove-invalid? #t)
             ) ;%session-key
      (let ((cred (and provider (pi-oauth-store-ref store provider))))
        (cond ((and expected (equal? provider "kimi-coding"))
               (%kimi-refresh store dir env rejected notify expected)
              ) ;
              ((not (%go-usable? cred dir)) #f)
              ((and (not rejected)
                 (pi-credential-access cred)
                 (pi-credential-expires cred)
                 (> (pi-credential-expires cred) (+ (pi-current-time-millis) 60000))
               ) ;and
               (pi-credential-access cred)
              ) ;
              ((equal? provider "gfcode-go-cn")
               (%refresh-for-request provider
                 store
                 dir
                 %go-usable?
                 (lambda (disk) (rotate! store disk env dir remove-invalid?))
                 notify
                 rejected
               ) ;%refresh-for-request
              ) ;
              ((equal? provider "kimi-coding")
               (%kimi-refresh store dir env rejected notify #f)
              ) ;
              (else (rotate! store cred env dir))
        ) ;cond
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
