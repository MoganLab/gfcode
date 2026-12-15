(define-library (liii pi ai models remote http)
  (export %catalog-get %catalog-limit)
  (import (scheme base) (liii list) (liii subprocess))
  (begin
    (define %catalog-limit 4194304)
    (define (reject msg)
      (error 'catalog-error msg)
    ) ;define
    (define (require! ok)
      (unless ok
        (reject "Invalid model catalog")
      ) ;unless
    ) ;define
    (define (nonempty? s)
      (and (string? s) (> (string-length s) 0))
    ) ;define
    ;; curl reads the secret header from stdin, never argv. Disable curlrc and URL globbing.
    (define* (%catalog-get url key (timeout 30) (limit %catalog-limit))
      (require!
        (and (nonempty? key)
          (every (lambda (c) (< 32 (char->integer c) 127)) (string->list key))
        ) ;and
      ) ;require!
      (let* ((cmd (list "curl"
                    "-q"
                    "--silent"
                    "--globoff"
                    "--proto"
                    "=http,https"
                    "--max-redirs"
                    "0"
                    "--max-time"
                    (number->string timeout)
                    "--max-filesize"
                    (number->string limit)
                    "--header"
                    "@-"
                    "--header"
                    "Accept: application/json"
                    "--write-out"
                    "%{http_code}"
                    "--url"
                    url
                  ) ;list
             ) ;cmd
             (proc (process-spawn cmd
                     :input  (string-append "Authorization: Bearer " key "\n")
                     :stdout 'pipe
                     :stderr 'discard
                   ) ;process-spawn
             ) ;proc
            ) ;
        (dynamic-wind (lambda () #f)
          (lambda ()
            (let loop
              ((size 0) (parts '()))
              (let ((chunk (process-read proc)))
                (cond
                 ((eof-object? chunk)
                  (unless (equal? (process-wait proc) 0)
                    (reject "Catalog unavailable; retry later")
                  ) ;unless
                  (let* ((all (apply string-append (reverse parts))) (end (- (string-length all) 3)))
                    (cons (string->number (substring all end)) (substring all 0 end))
                  ) ;let*
                 ) ;
                 ((> (+ size (string-length chunk)) (+ limit 3)) (reject "Catalog too large"))
                 (else (loop (+ size (string-length chunk)) (cons chunk parts)))
                ) ;cond
              ) ;let
            ) ;let
          ) ;lambda
          (lambda ()
            (when (process-alive? proc)
              (process-kill proc)
            ) ;when
            (process-close proc)
          ) ;lambda
        ) ;dynamic-wind
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
