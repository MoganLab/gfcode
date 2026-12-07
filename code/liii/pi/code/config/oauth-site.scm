(define-library (liii pi code config oauth-site)
  (export pi-oauth-site)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii uri)
    (liii pi code config user-providers)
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
      (let* ((entry (pi-load-provider-entry config-dir "gfcode-go-cn"))
             (site
               (and entry
                 (catch #t
                   (lambda () (%site (pi-provider-entry-base-url entry)))
                   (lambda args #f)
                 ) ;catch
               ) ;and
             ) ;site
            ) ;
        (or site
          (error 'oauth-site-error
            (string-append config-dir
              "/models/gfcode-go-cn.json: invalid or missing baseUrl"
            ) ;string-append
          ) ;error
        ) ;or
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
