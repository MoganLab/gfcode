;; Local HTTP fixture for the token protocol and browser login tests. Only
;; the listening port is written to stdout; unexpected requests fail the test.
(import (scheme base)
  (scheme char)
  (scheme file)
  (scheme process-context)
  (liii net)
  (liii string)
  (liii uri record)
  (liii http)
  (liii path)
  (liii base64)
  (liii json)
  (liii pi ai auth oauth authorization-code)
) ;import

(define mode (car (reverse (command-line))))

(define protocol? (equal? mode "protocol"))

(define redirect #f)

(define challenge #f)

(define count 0)

(define (fields text)
  (map
    (lambda (part)
      (let ((i (string-position "=" part)))
        (cons (uri-decode (substring part 0 i)) (uri-decode (substring part (+ i 1))))
      ) ;let
    ) ;lambda
    (string-split text "&")
  ) ;map
) ;define

(define (field alist key)
  (cdr (assoc key alist))
) ;define

(define (more conn text)
  (when (> (string-length text) 16384)
    (error "oversized fixture request")
  ) ;when
  (let ((chunk (net-conn-read conn 256)))
    (unless (bytevector? chunk)
      (error "short fixture request")
    ) ;unless
    (string-append text (utf8->string chunk))
  ) ;let
) ;define

(define (read-request conn)
  (let loop
    ((text ""))
    (let ((i (string-position "\r\n\r\n" text)))
      (if (not i)
        (loop (more conn text))
        (let* ((lines (string-split (substring text 0 i) "\r\n"))
               (request (string-split (car lines) " "))
               (headers
                 (map
                   (lambda (line)
                     (let ((n (string-position ":" line)))
                       (cons (string-downcase (substring line 0 n))
                         (string-trim-both (substring line (+ n 1)))
                       ) ;cons
                     ) ;let
                   ) ;lambda
                   (cdr lines)
                 ) ;map
               ) ;headers
               (size
                 (string->number (cdr (or (assoc "content-length" headers) '(""
                                                                             . "0"))))
               ) ;size
               (body (substring text (+ i 4)))
              ) ;
          (if (< (string-length body) size)
            (loop (more conn text))
            (list (car request) (cadr request) headers body)
          ) ;if
        ) ;let*
      ) ;if
    ) ;let
  ) ;let
) ;define

(define (headless?)
  (path-exists? (path-join mode "headless"))
) ;define

(define (result-page state)
  (let* ((fields `(("code" . "demo+1/=") ("state" . ,state)))
         (receipt
           (string-append "gf1." (base64url-encode (string->utf8 (json->string fields))))
         ) ;receipt
        ) ;
    (json->string (cons (cons "receipt" receipt) fields))
  ) ;let*
) ;define

(define (page! target)
  (let ((query (fields (cadr (string-split target "?")))))
    (set! redirect (field query "redirect_uri"))
    (set! challenge (field query "code_challenge"))
    (unless (and (string-starts? redirect "http://127.0.0.1:")
              (equal? "S256" (field query "code_challenge_method"))
            ) ;and
      (error "invalid login page")
    ) ;unless
    (if (headless?)
      (result-page (field query "state"))
      (begin
        (http-ok?
          (http-get
            (string-append redirect
              "?state="
              (field query "state")
              (if (path-exists? (path-join mode "deny")) "&error=access_denied" "&code=test")
            ) ;string-append
            :timeout 3
          ) ;http-get
        ) ;http-ok?
        ""
      ) ;begin
    ) ;if
  ) ;let
) ;define

(define (protocol-form? f)
  (and (equal? (field f "client_id") "gfcode-client")
    (cond
     ((equal? (field f "grant_type") "authorization_code")
      (and (= (length f) 5)
        (equal? (field f "code") "one+&")
        (equal? (field f "redirect_uri") "http://127.0.0.1:7777/callback")
        (equal? (field f "code_verifier") "verifier")
      ) ;and
     ) ;
     (else (and (= (length f) 3)
             (equal? (field f "grant_type") "refresh_token")
             (equal? (field f "refresh_token") "refresh+&")
           ) ;and
     ) ;else
    ) ;cond
  ) ;and
) ;define

(define (token! headers body)
  (let ((f (fields body)))
    (unless
      (and (equal? (field headers "content-type") "application/x-www-form-urlencoded")
        (if protocol?
          (protocol-form? f)
          (if (equal? (field f "grant_type") "refresh_token")
            (equal? (field f "refresh_token") "fixture-refresh")
            (and (equal? (field f "code") (if (headless?) "demo+1/=" "test"))
              (equal? (field f "client_id") "gfcode-client")
              (equal? (field f "grant_type") "authorization_code")
              (equal? (field f "redirect_uri") redirect)
              (equal? (pi-oauth-pkce-challenge (field f "code_verifier")) challenge)
            ) ;and
          ) ;if
        ) ;if
      ) ;and
      (error "invalid token request")
    ) ;unless
    (set! count (+ count 1))
    (unless protocol?
      (path-write-text (path-join mode "count") (number->string count))
    ) ;unless
    (when (and (not protocol?) (path-exists? (path-join mode "block-save")))
      (path-unlink (path-join mode "auth.json"))
      (path-mkdir (path-join mode "auth.json"))
    ) ;when
    (json->string `(("access_token"
                     . ,(if protocol?
                          "access"
                          (string-append "fixture-access-"
                            (number->string count))))
                    ("refresh_token"
                     . ,(if protocol? "refresh+&" "fixture-refresh"))
                    ("expires_in" . 3600))
    ) ;json->string
  ) ;let
) ;define

(define catalogs 0)

(define (catalog! headers body)
  (unless
    (and (equal? (field headers "authorization")
           (string-append "Bearer fixture-access-" (number->string count))
         ) ;equal?
      (not (assoc "model" headers))
      (equal? (field headers "accept") "application/json")
      (equal? body "")
    ) ;and
    (error "invalid catalog request")
  ) ;unless
  (set! catalogs (+ catalogs 1))
  (path-write-text (path-join mode "catalog-count") (number->string catalogs))
  "{\"object\":\"list\",\"data\":[{\"id\":\"fixture/id\",\"object\":\"model\",\"name\":\"test\",\"api\":\"openai-completions\",\"reasoning\":false,\"thinkingLevelMap\":{\"off\":\"off\"},\"input\":[\"text\"],\"contextWindow\":10,\"maxTokens\":2}]}"
) ;define

(define (respond conn)
  (let* ((req (read-request conn))
         (method (car req))
         (target (cadr req))
         (scenario (and (equal? target "/api/v1/oauth2/gfcode_models")
                     (path-exists? (path-join mode "scenario"))
                     (path-read-text (path-join mode "scenario"))
                   ) ;and
         ) ;scenario
         (status
           (cond ((equal? scenario "redirect") "302 Found\r\nLocation: /redirect-target")
                 ((equal? scenario "unauthorized") "401 Unauthorized")
                 ((and (equal? target "/api/v1/oauth2/token")
                    (path-exists? (path-join mode "reject-refresh"))
                  ) ;and
                  "400 Bad Request"
                 ) ;
                 ((and (equal? target "/api/v1/oauth2/token")
                    (path-exists? (path-join mode "expired-code"))
                  ) ;and
                  (set! count (+ count 1))
                  (path-write-text (path-join mode "count") (number->string count))
                  "400 Bad Request"
                 ) ;
                 ((equal? mode "refresh-revoked") "400 Bad Request")
                 ((equal? mode "refresh-unavailable") "503 Service Unavailable")
                 (else "200 OK")
           ) ;cond
         ) ;status
         (body
           (cond
            ((and (equal? method "GET") (equal? target "/api/v1/oauth2/gfcode_models"))
             (let ((model (catalog! (caddr req) (cadddr req))))
               (cond ((equal? scenario "timeout") (sleep 32) model)
                     ((equal? scenario "large") (make-string 4194305 #\x))
                     (else model)
               ) ;cond
             ) ;let
            ) ;
            ((and (equal? method "POST") (equal? target "/api/v1/oauth2/token"))
             (if (equal? status "200 OK")
               (token! (caddr req) (cadddr req))
               "{\"error\":\"invalid_grant\"}"
             ) ;if
            ) ;
            ((and (not protocol?)
               (equal? method "GET")
               (string-starts? target "/oauth2-login.html?")
             ) ;and
             (page! target)
            ) ;
            ((equal? target "/redirect-target")
             (path-write-text (path-join mode "followed") "1")
             ""
            ) ;
            (else (error "unexpected fixture request"))
           ) ;cond
         ) ;body
        ) ;
    (net-conn-write conn
      (string-append "HTTP/1.1 "
        status
        "\r\nConnection: close\r\nContent-Length: "
        (number->string (string-length body))
        "\r\n\r\n"
        body
      ) ;string-append
    ) ;net-conn-write
  ) ;let*
) ;define
(call-with-net-listener 'tcp
  "127.0.0.1:0"
  (lambda (ln)
    (display (net-listener-port ln))
    (newline)
    (flush-output-port)
    (let loop
      ()
      (call-with-net-conn (net-accept ln) respond)
      (loop)
    ) ;let
  ) ;lambda
) ;call-with-net-listener
