(define-library (liii pi ai auth oauth site)
  (export pi-oauth-site)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii uri)
    (scheme file)
    (liii path)
    (liii json)
  ) ;import
  (begin
    (define (%invalid-char? c)
      (or (char<=? c #\space) (= (char->integer c) 127) (memv c '(#\? #\# #\\)))
    ) ;define
    (define (%authority-ok? uri)
      (let* ((a (uri-authority uri)) (h (uri-host uri)) (p (uri-explicit-port uri)))
        (and (string? h)
          (> (string-length h) 0)
          (string-every
            (lambda (c) (or (char-alphabetic? c) (char-numeric? c) (memv c '(#\.
                                                                             #\-))))
            h
          ) ;string-every
          (or (equal? a h)
            (and (integer? p)
              (<= 1 p 65535)
              (equal? a (string-append h ":" (number->string p)))
            ) ;and
          ) ;or
        ) ;and
      ) ;let*
    ) ;define
    (define (%site value)
      (and (string? value)
        (not (string-any %invalid-char? value))
        (or (string-starts? value "https://") (string-starts? value "http://"))
        (%authority-ok? (string->uri value))
        (string-trim-right value (lambda (c) (char=? c #\/)))
      ) ;and
    ) ;define
    (define (pi-oauth-site config-dir)
      (let ((file (path->string (path-join config-dir "models/gfcode-go-cn.json"))))
        (catch #t
          (lambda ()
            (if (file-exists? file)
              (let ((obj (string->json (path-read-text (path file)))))
                (unless (json-object? obj)
                  (error "expected object")
                ) ;unless
                (or (if (json-contains-key? obj "baseUrl")
                      (%site (json-ref obj "baseUrl"))
                      "https://liiistem.cn"
                    ) ;if
                  (error "invalid baseUrl")
                ) ;or
              ) ;let
              "https://liiistem.cn"
            ) ;if
          ) ;lambda
          (lambda args (error 'oauth-site-error (string-append file ": invalid baseUrl")))
        ) ;catch
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
