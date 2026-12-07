'(liii pi ai auth oauth authorization-code)
(define-library (liii pi ai auth oauth authorization-code)
  (export pi-oauth-browser-authorization pi-oauth-pkce-challenge
    pi-oauth-code-exchange pi-oauth-code-refresh
  ) ;export
  (import (scheme base)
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
        `((url . ,(string-append site "/oauth2-login.html?" query))
          (state . ,state)
          (verifier . ,verifier))
      ) ;let*
    ) ;define
    (define (%credential response)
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
        ) ;pi-credential
      ) ;let*
    ) ;define
    (define (%token site fields post)
      (let* ((response
               (catch #t
                 (lambda ()
                   (post (string-append site "/api/v1/oauth2/token")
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
          (error 'oauth-http-error "Token endpoint rejected request" status)
        ) ;unless
        (catch #t
          (lambda () (%credential response))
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
  ) ;begin
) ;define-library
