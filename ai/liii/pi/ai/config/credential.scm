;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai config credential)
  (import (scheme base) (liii base) (liii error))
  (export pi-credential pi-credential? pi-credential-provider pi-credential-key
    pi-credential-type pi-credential->json pi-credential-access
    pi-credential-refresh pi-credential-expires pi-credential-region
    pi-credential-oauth?
  ) ;export
  (begin

    (define*-record-type <pi-credential>
      (pi-credential provider
        key
        (type "api_key")
        (access #f)
        (refresh #f)
        (expires #f)
        (region #f)
      ) ;pi-credential
      pi-credential?
      (provider pi-credential-provider)
      (key pi-credential-key)
      (type pi-credential-type)
      (access pi-credential-access)
      (refresh pi-credential-refresh)
      (expires pi-credential-expires)
      (region pi-credential-region)
    ) ;define*-record-type

    (define (pi-credential-oauth? c)
      (and (pi-credential? c) (equal? (pi-credential-type c) "oauth"))
    ) ;define

    (define (pi-credential->json c)
      (unless (pi-credential? c)
        (type-error "pi-credential->json: expected pi-credential" c)
      ) ;unless
      (if (pi-credential-oauth? c)
        (append (list (cons "provider" (pi-credential-provider c))
                  (cons "type" "oauth")
                  (cons "access" (pi-credential-access c))
                  (cons "refresh" (pi-credential-refresh c))
                  (cons "expires" (pi-credential-expires c))
                ) ;list
          (if (pi-credential-region c)
            (list (cons "region" (pi-credential-region c)))
            '()
          ) ;if
        ) ;append
        (list (cons "provider" (pi-credential-provider c))
          (cons "type" (pi-credential-type c))
          (cons "key" (pi-credential-key c))
        ) ;list
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
