'(liii pi ai auth oauth authorization-code)
(define-library (liii pi ai auth oauth authorization-code)
  (export pi-oauth-browser-authorization pi-oauth-pkce-challenge
    pi-oauth-code-exchange pi-oauth-code-refresh pi-oauth-validate-manual-input
  ) ;export
  (import (scheme base)
    (scheme char)
    (scheme inexact)
    (liii json)
    (liii http)
    (liii pi ai time)
    (liii pi ai config credential)
    (liii os)
    (liii base64)
    (liii hashlib)
    (liii uri)
    (liii string)
  ) ;import
  (begin
    (define (pi-oauth-pkce-challenge verifier)
      (let ((hex (sha256 verifier)) (digest (make-bytevector 32)))
        (do ((i 0 (+ i 1)))
          ((= i 32) (base64url-encode digest))
          (let ((start (* 2 i)))
            (bytevector-u8-set! digest
              i
              (string->number (substring hex start (+ start 2)) 16)
            ) ;bytevector-u8-set!
          ) ;let
        ) ;do
      ) ;let
    ) ;define

    (define (%form fields)
      (string-join
        (map
          (lambda (field)
            (string-append (uri-encode (car field)) "=" (uri-encode (cdr field)))
          ) ;lambda
          fields
        ) ;map
        "&"
      ) ;string-join
    ) ;define

    (define (pi-oauth-browser-authorization site redirect-uri)
      (let* ((state (base64url-encode (urandom 32)))
             (verifier (base64url-encode (urandom 32)))
             (query
               (%form `(("response_type" . "code")
                        ("client_id" . "gfcode-client")
                        ("scope" . "gfcode")
                        ("redirect_uri" . ,redirect-uri)
                        ("state" . ,state)
                        ("code_challenge" . ,(pi-oauth-pkce-challenge verifier))
                        ("code_challenge_method" . "S256"))
               ) ;%form
             ) ;query
            ) ;
        `((url . ,(string-append (%endpoint site "/oauth2-login.html?") query))
          (state . ,state)
          (verifier . ,verifier))
      ) ;let*
    ) ;define
    (define (%endpoint site suffix)
      (string-append (string-trim-right site (lambda (c) (char=? c #\/))) suffix)
    ) ;define
    (define (%credential response site)
      (let* ((json (string->json (response 'text)))
             (a (json-ref-string json "access_token" ""))
             (r (json-ref-string json "refresh_token" ""))
             (ttl (json-ref-number json "expires_in" 0))
            ) ;
        (unless (and (> (string-length a) 0)
                  (> (string-length r) 0)
                  (real? ttl)
                  (finite? ttl)
                  (> ttl 0)
                ) ;and
          (error "fields")
        ) ;unless
        (pi-credential (string-copy "gfcode-go-cn")
          #f
          "oauth"
          a
          r
          (+ (pi-current-time-millis) (floor (* ttl 1000)))
          site
        ) ;pi-credential
      ) ;let*
    ) ;define
    (define (%invalid-refresh? fields status response)
      (and (equal? (cdr (assoc "grant_type" fields)) "refresh_token")
        (<= 400 status 499)
        (not (= status 429))
        (catch #t
          (lambda ()
            (member (json-ref-string (string->json (response 'text)) "error" "")
              '("invalid_grant" "refresh_token_revoked" "refresh_token_expired")
            ) ;member
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define
    (define (%token site fields post)
      (let* ((response
               (catch #t
                 (lambda ()
                   (post (%endpoint site "/api/v1/oauth2/token")
                     :data (%form fields)
                     :headers
                     '(("Content-Type" . "application/x-www-form-urlencoded"))
                     :timeout          30
                     :follow-redirects #f
                   ) ;post
                 ) ;lambda
                 (lambda args (error 'oauth-transport-error "Token request failed"))
               ) ;catch
             ) ;response
             (status (response 'status-code))
            ) ;
        (unless (<= 200 status 299)
          (if (%invalid-refresh? fields status response)
            (error 'oauth-invalid-refresh
              "Refresh token expired or revoked; please log in again"
            ) ;error
            (error 'oauth-http-error "Token endpoint rejected request" status)
          ) ;if
        ) ;unless
        (catch #t
          (lambda () (%credential response site))
          (lambda args (error 'oauth-response-error "Invalid token response"))
        ) ;catch
      ) ;let*
    ) ;define
    (define* (pi-oauth-code-exchange site code redirect verifier (post http-post))
      (%token site
        `(("grant_type" . "authorization_code")
          ("code" . ,code)
          ("redirect_uri" . ,redirect)
          ("client_id" . "gfcode-client")
          ("code_verifier" . ,verifier))
        post
      ) ;%token
    ) ;define*
    (define* (pi-oauth-code-refresh site refresh-token (post http-post))
      (%token site
        `(("grant_type" . "refresh_token")
          ("refresh_token" . ,refresh-token)
          ("client_id" . "gfcode-client"))
        post
      ) ;%token
    ) ;define*

    (define (%validate-fields code state expected-state)
      (cond
       ((not
          (and (string? code)
            (<= 1 (string-length code) 2048)
            (string-every (lambda (c) (<= 33 (char->integer c) 126)) code)
          ) ;and
        ) ;not
        'bad-code
       ) ;
       ((not (and (string? state) (not (string-null? state)) (equal? state expected-state))
        ) ;not
        'bad-state
       ) ;
       (else code)
      ) ;cond
    ) ;define

    (define (%decode-receipt receipt expected-state)
      (catch #t
        (lambda ()
          (let* ((payload (substring receipt 4))
                 (bytes (base64url-decode payload))
                 (obj (and (equal? payload (base64url-encode bytes))
                        (string->json (utf8->string bytes))
                      ) ;and
                 ) ;obj
                ) ;
            (if (and (json-object? obj)
                  (= (length obj) 2)
                  (assoc "code" obj)
                  (assoc "state" obj)
                ) ;and
              (%validate-fields (cdr (assoc "code" obj))
                (cdr (assoc "state" obj))
                expected-state
              ) ;%validate-fields
              'bad-receipt
            ) ;if
          ) ;let*
        ) ;lambda
        (lambda args 'bad-receipt)
      ) ;catch
    ) ;define

    (define (%wrapped-field? text)
      (let ((lower (string-downcase text)))
        (or (string-starts? text "gf1.")
          (string-starts? lower "http://")
          (string-starts? lower "https://")
          (and (memv (string-ref text 0) '(#\{ #\[ #\"))
            (catch #t (lambda () (string->json text) #t) (lambda args #f))
          ) ;and
        ) ;or
      ) ;let
    ) ;define

    (define (pi-oauth-validate-manual-input receipt code state expected-state)
      (cond
       ((equal? receipt "")
        (let ((result (%validate-fields code state expected-state)))
          (cond ((symbol? result) result)
                ((or (%wrapped-field? code) (%wrapped-field? state)) 'bad-field)
                (else result)
          ) ;cond
        ) ;let
       ) ;
       ((not (and (string? receipt) (string-starts? receipt "gf1."))) 'bad-receipt)
       (else
         (let ((result (%decode-receipt receipt expected-state)))
           (cond ((symbol? result) result)
                 ((and (or (equal? code "") (equal? code result))
                    (or (equal? state "") (equal? state expected-state))
                  ) ;and
                  result
                 ) ;
                 (else 'mixed)
           ) ;cond
         ) ;let
       ) ;else
      ) ;cond
    ) ;define
  ) ;begin
) ;define-library
