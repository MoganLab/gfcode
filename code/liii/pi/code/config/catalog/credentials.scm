(define-library (liii pi code config catalog credentials)
  (export %context kind-of access-of capture-of refresh-of %catalog-context
    %go-context %catalog-stamp %catalog-key-stamp %catalog-login-stamp
    %catalog-ready?
  ) ;export
  (import (scheme base)
    (liii hashlib)
    (liii json)
    (liii list)
    (liii path)
    (liii string)
    (liii pi ai providers registry)
    (liii pi ai config credential)
    (liii pi ai auth)
    (liii pi ai auth storage)
    (liii pi ai auth oauth resolve)
    (liii pi ai auth oauth site)
    (liii pi ai auth oauth store)
    (liii pi ai auth oauth session)
    (liii pi ai auth oauth gfcode-go-cn)
    (liii pi ai auth oauth kimi-session)
  ) ;import
  (begin
    (define-record-type <credential-context>
      (%context kind access capture refresh)
      context?
      (kind kind-of)
      (access access-of)
      (capture capture-of)
      (refresh refresh-of)
    ) ;define-record-type

    ;; Only the selected provider's saved login is eligible. No inference fallbacks.
    (define (literal entry key)
      (let ((v (json-ref entry key)))
        (and (string? v)
          (not (string-null? (string-trim-both v)))
          (not (string-contains? v "$"))
          (not (string-starts? v "!"))
          v
        ) ;and
      ) ;let
    ) ;define
    (define (saved-key dir provider)
      (let* ((auth (pi-auth-read-json (path-join dir "auth.json")))
             (entry (and (json-object? auth) (json-ref auth provider)))
             (key (and (json-object? entry) (literal entry "key")))
            ) ;
        (and key
          (equal? (json-ref entry "type") "api_key")
          (every (lambda (c) (< 32 (char->integer c) 127)) (string->list key))
          key
        ) ;and
      ) ;let*
    ) ;define
    (define (go-credential dir)
      (pi-find-oauth-credential "gfcode-go-cn" (pi-load-auth dir))
    ) ;define
    (define (go-snapshot dir)
      (let ((cred (go-credential dir)))
        (and cred
          (list (pi-credential-region cred)
            (pi-credential-access cred)
            (pi-credential-refresh cred)
          ) ;list
        ) ;and
      ) ;let
    ) ;define
    (define (%catalog-ready? dir provider kind)
      (catch #t
        (lambda ()
          (cond
           ((not (memq kind (pi-provider-catalog-kinds provider))) #f)
           ((eq? kind 'api-key) (and (saved-key dir provider) #t))
           ((equal? provider "gfcode-go-cn") (%go-usable? (go-credential dir) dir))
           ((equal? provider "kimi-coding")
            (let ((entry (%kimi-disk dir)))
              (and entry
                (equal? (json-ref entry "type") "oauth")
                (literal entry "access")
                (literal entry "refresh")
                #t
              ) ;and
            ) ;let
           ) ;
           (else #f)
          ) ;cond
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define
    ;; Jobs carry a digest of the submitted login, never the login itself.
    (define (%catalog-login-stamp access refresh region)
      (%kimi-oauth-stamp access refresh region)
    ) ;define
    (define (%catalog-key-stamp provider key)
      (let ((literal (string-trim-both key)))
        (cond ((equal? provider "kimi-coding") (%kimi-key-stamp literal))
              ((memq 'api-key (pi-provider-catalog-kinds provider)) (sha256 literal))
              (else #f)
        ) ;cond
      ) ;let
    ) ;define
    (define (%catalog-stamp dir provider)
      (cond ((equal? provider "kimi-coding") (%kimi-stamp (%kimi-disk dir)))
            ((equal? provider "gfcode-go-cn")
             (let ((snapshot (go-snapshot dir)))
               (and snapshot (sha256 (json->string (list->vector snapshot))))
             ) ;let
            ) ;
            ((memq 'api-key (pi-provider-catalog-kinds provider))
             (let ((key (saved-key dir provider)))
               (and key (sha256 key))
             ) ;let
            ) ;
            (else #f)
      ) ;cond
    ) ;define
    (define (%go-context dir site access refresh session)
      (define (snapshot)
        (if session (session) (go-snapshot dir))
      ) ;define
      (define (capture key)
        (let ((id (snapshot)))
          (lambda ()
            (and id
              (equal? site (pi-oauth-site dir))
              (equal? id (snapshot))
              (or (not (pair? id)) (and (equal? site (car id)) (equal? key (cadr id))))
            ) ;and
          ) ;lambda
        ) ;let
      ) ;define
      (define (resolve rejected)
        (%session-key (%session-store #f '() dir)
          "gfcode-go-cn"
          '()
          dir
          #f
          rejected
          #f
          (not rejected)
        ) ;%session-key
      ) ;define
      (%context 'oauth
        (or access (lambda () (resolve #f)))
        capture
        (or refresh resolve)
      ) ;%context
    ) ;define
    (define (kimi-context dir expected)
      (define stamp expected)
      (define store (pi-make-oauth-store '()))
      (define (current?)
        (and stamp (equal? stamp (%kimi-stamp (%kimi-disk dir))))
      ) ;define
      (define (renew rejected)
        (and (current?)
          (let* ((key (%session-key store "kimi-coding" '() dir #f rejected stamp))
                 (entry (%kimi-disk dir))
                ) ;
            (and key
              (equal? key (json-ref entry "access"))
              (begin
                (set! stamp (%kimi-stamp entry))
                key
              ) ;begin
            ) ;and
          ) ;let*
        ) ;and
      ) ;define
      (%context 'oauth
        (lambda () (renew #f))
        (lambda (key)
          (lambda () (and (current?) (equal? key (json-ref (%kimi-disk dir) "access"))))
        ) ;lambda
        renew
      ) ;%context
    ) ;define
    (define (%catalog-context dir provider kind expected)
      (define (current?)
        (and expected (equal? expected (%catalog-stamp dir provider)))
      ) ;define
      (unless (and (%catalog-ready? dir provider kind) (current?))
        (error 'catalog-error "Saved login changed or unavailable")
      ) ;unless
      (cond
       ((eq? kind 'api-key)
        (%context 'api-key
          (lambda () (saved-key dir provider))
          (lambda (key)
            (lambda () (and (current?) (equal? key (saved-key dir provider))))
          ) ;lambda
          #f
        ) ;%context
       ) ;
       ((equal? provider "kimi-coding") (kimi-context dir expected))
       (else (error 'catalog-error "Unsupported model catalog"))
      ) ;cond
    ) ;define
  ) ;begin
) ;define-library
