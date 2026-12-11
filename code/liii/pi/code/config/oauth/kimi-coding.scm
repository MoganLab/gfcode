(define-library (liii pi code config oauth kimi-coding)
  (export %kimi-disk %kimi-refresh %kimi-stamp %kimi-oauth-stamp %kimi-key-stamp)
  (import (scheme base)
    (liii hashlib)
    (liii list)
    (liii json)
    (liii path)
    (liii pi ai auth storage)
    (liii pi ai config credential)
    (liii pi ai auth oauth resolve)
    (liii pi ai auth oauth store)
    (liii pi code config oauth oauth-public refresh)
  ) ;import
  (begin
    (define (%kimi-disk dir)
      (let ((obj (pi-auth-read-json (path-join dir "auth.json"))))
        (and obj (json-ref obj "kimi-coding"))
      ) ;let
    ) ;define
    (define (%kimi-stamp entry)
      (and (pair? entry)
        (sha256
          (json->string
            (list->vector (map (lambda (k) (json-ref entry k))
                            '("type" "key" "region" "access" "refresh")
                          ) ;map
            ) ;list->vector
          ) ;json->string
        ) ;sha256
      ) ;and
    ) ;define
    (define (%kimi-oauth-stamp access refresh region)
      (%kimi-stamp
        (append `(("type" . "oauth")
                  ("access" . ,access)
                  ("refresh" . ,refresh))
          (if region `(("region" . ,region)) '())
        ) ;append
      ) ;%kimi-stamp
    ) ;define
    (define (%kimi-key-stamp key)
      (%kimi-stamp `(("type" . "api_key") ("key" . ,key)))
    ) ;define
    (define (%kimi-refresh store dir env rejected notify expected)
      (define (rotate disk)
        (let ((stamp (%kimi-oauth-stamp (pi-credential-access disk)
                       (pi-credential-refresh disk)
                       (pi-credential-region disk)
                     ) ;%kimi-oauth-stamp
              ) ;stamp
             ) ;
          (define (update! cred)
            (%auth-update! (path dir)
              (lambda (old)
                (unless (equal? stamp (%kimi-stamp (json-ref old "kimi-coding")))
                  (error "Login changed")
                ) ;unless
                (if cred
                  (pi-auth-replace-entry old
                    "kimi-coding"
                    (append `(("type" . "oauth")
                              ("access" . ,(pi-credential-access cred))
                              ("refresh" . ,(pi-credential-refresh cred))
                              ("expires" . ,(pi-credential-expires cred)))
                      (if (pi-credential-region cred)
                        `(("region" . ,(pi-credential-region cred)))
                        '()
                      ) ;if
                    ) ;append
                  ) ;pi-auth-replace-entry
                  (filter
                    (lambda (e) (not (equal? (car e) "kimi-coding")))
                    old
                  ) ;filter
                ) ;if
              ) ;lambda
            ) ;%auth-update!
          ) ;define
          (define (exchange cred env)
            (unless (equal? stamp (%kimi-stamp (%kimi-disk dir)))
              (error "Login changed")
            ) ;unless
            (pi-force-refresh-oauth-credential-key cred
              env
              (lambda (c) (update! c) (pi-oauth-store-set! store c))
              (lambda (p) (update! #f) (pi-oauth-store-remove! store p))
            ) ;pi-force-refresh-oauth-credential-key
          ) ;define
          (exchange disk (list env))
        ) ;let
      ) ;define
      (%refresh-for-request "kimi-coding"
        store
        dir
        (lambda (disk d)
          (and disk (or (not expected) (equal? expected (%kimi-stamp (%kimi-disk d)))))
        ) ;lambda
        rotate
        notify
        rejected
      ) ;%refresh-for-request
    ) ;define
  ) ;begin
) ;define-library
