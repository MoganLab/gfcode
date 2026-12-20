;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code config request-model)
  (export pi-derive-request-model)
  (import (scheme base)
    (liii pi ai auth oauth resolve)
    (liii pi ai auth oauth store)
    (liii pi ai config credential)
    (liii pi ai models route)
    (liii pi code config)
  ) ;import
  (begin
    (define (matching-store cfg provider auth)
      (let* ((store (pi-cfg-ref cfg 'oauth-store #f))
             (old (and store (pi-oauth-store-ref store provider)))
             (disk (pi-find-oauth-credential provider auth))
            ) ;
        (cond ((and (not old) (not disk)) store)
              ((or (not old) (not disk)) #f)
              ((and (equal? (pi-credential-refresh old) (pi-credential-refresh disk))
                 (equal? (pi-credential-region old) (pi-credential-region disk))
               ) ;and
               store
              ) ;
              (else #f)
        ) ;cond
      ) ;let*
    ) ;define

    (define* (pi-derive-request-model cfg provider model-id (parsed #f))
      (let* ((config-dir (pi-cfg-config-dir cfg))
             (models-store (pi-cfg-ref cfg 'models-store '()))
             (auth (pi-load-auth config-dir))
             (api-key (pi-resolve-provider-key provider auth '() config-dir))
             (raw-meta (pi-resolve-model-metadata provider model-id models-store))
             (meta (pi-ensure-catalog-meta raw-meta provider model-id models-store))
             (supports (pi-model-supports-thinking? models-store provider model-id))
             (next
               (pi-sync-oauth-refresh-hook
                 (pi-cfg-merge cfg
                   (list (cons 'oauth-store (matching-store cfg provider auth))
                     (cons 'provider provider)
                     (cons 'provider-api (pi-cfg-provider-api cfg provider model-id))
                     (cons 'headers
                       (pi-resolve-request-headers models-store provider model-id api-key)
                     ) ;cons
                     (cons 'model-id model-id)
                     (cons 'model-meta meta)
                     (cons 'api-key api-key)
                     (cons 'supports-thinking supports)
                     (cons 'proxy-url (pi-cfg-provider-proxy cfg provider))
                   ) ;list
                 ) ;pi-cfg-merge
               ) ;pi-sync-oauth-refresh-hook
             ) ;next
            ) ;
        (if
          (and parsed (not (equal? provider (pi-cfg-ref cfg 'provider))))
          (augment-pi-config next parsed)
          next
        ) ;if
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
