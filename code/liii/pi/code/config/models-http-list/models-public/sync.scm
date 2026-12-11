(define-library (liii pi code config models-http-list models-public sync)
  (export %provider-key-context %sync! %context %key-context)
  (import (scheme base)
    (only (srfi srfi-1) delete-duplicates)
    (liii json)
    (scheme process-context)
    (scheme file)
    (liii list)
    (liii time)
    (liii path)
    (liii os)
    (liii subprocess)
  ) ;import
  (begin
    (define (%provider-key-context dir provider env-name . valid)
      (%key-context (lambda () (and env-name (get-environment-variable env-name)))
        (lambda ()
          (let* ((p (path->string (path-join dir "auth.json")))
                 (auth (and (file-exists? p) (string->json (path-read-text p))))
                 (entry (and auth (json-contains-key? auth provider) (json-ref auth provider)))
                ) ;
            (and (or (null? valid) ((car valid)))
              (json-object? entry)
              (equal? (json-ref-string entry "type" "") "api_key")
              (json-ref-string entry "key" "")
            ) ;and
          ) ;let*
        ) ;lambda
      ) ;%key-context
    ) ;define
    (define limit 4194304)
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
    (define (get url key)
      (require!
        (and (nonempty? key)
          (every (lambda (c) (< 32 (char->integer c) 127)) (string->list key))
        ) ;and
      ) ;require!
      (let* ((cmd (list "curl" "-q" "--silent" "--globoff" "--proto"
                    "=http,https" "--max-redirs" "0" "--max-time" "30"
                    "--max-filesize" "4194304" "--header" "@-" "--header"
                    "Accept: application/json" "--write-out" "%{http_code}"
                    "--url" url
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
    ) ;define
    (define (report-error status kind)
      (reject
        (case status
         ((401)
          (if (eq? kind 'api-key) "Check the saved API key" "Please sign in again")
         ) ;
         ((403) "No permission to read catalog")
         ((404) "Model catalog endpoint not deployed")
         (else "Catalog unavailable; retry later")
        ) ;case
      ) ;reject
    ) ;define
    (define (locked dir thunk)
      (let ((p (path-join dir ".model-catalog-commit")))
        (let loop
          ((attempts 100))
          (cond
           ((catch #t (lambda () (mkdir (path->string p))) (lambda args #f))
            (let ((result
                    (dynamic-wind (lambda () #f)
                      (lambda () (catch #t thunk (lambda args 'commit-error)))
                      (lambda () (rmdir (path->string p)))
                    ) ;dynamic-wind
                  ) ;result
                 ) ;
              (if (eq? result 'commit-error)
                (reject "Catalog preflight failed; retry sync")
                result
              ) ;if
            ) ;let
           ) ;
           ((zero? attempts) (reject "Catalog busy; retry later"))
           (else (sleep 0.02) (loop (- attempts 1)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define
    (define (guard-catalog thunk)
      (let ((result
              (catch #t
                thunk
                (lambda (tag . args)
                  (cond ((eq? tag 'catalog-error) (caar args))
                        ((eq? tag 'model-write-error) "Model file preflight failed")
                        (else "Model catalog update failed; retry later")
                  ) ;cond
                ) ;lambda
              ) ;catch
            ) ;result
           ) ;
        (if (string? result) (reject result) result)
      ) ;let
    ) ;define
    (define-record-type <credential-context>
      (%context kind access capture refresh)
      context?
      (kind kind-of)
      (access access-of)
      (capture capture-of)
      (refresh refresh-of)
    ) ;define-record-type
    ;; Each resolver is restricted to the registered provider's environment or saved api_key.
    (define (%key-context env-key saved-key)
      (define (identity)
        (let ((env (env-key)))
          (if (nonempty? env) (cons 'env env) (cons 'saved (saved-key)))
        ) ;let
      ) ;define
      (%context 'api-key
        (lambda () (cdr (identity)))
        (lambda (token)
          (let ((snapshot (identity)))
            (lambda () (and (equal? token (cdr snapshot)) (equal? snapshot (identity))))
          ) ;let
        ) ;lambda
        #f
      ) ;%context
    ) ;define
    (define (%sync! dir ctx kinds url decode commit! http)
      (guard-catalog
        (lambda ()
          (require! (memq (kind-of ctx) kinds))
          (let ((current? #f))
            (define (send token)
              (require! (nonempty? token))
              (set! current? ((capture-of ctx) token))
              (require! (current?))
              ((or http get) url token)
            ) ;define
            (let* ((key ((access-of ctx)))
                   (first (send key))
                   (response
                     (if (and (= (car first) 401) (eq? (kind-of ctx) 'oauth) (refresh-of ctx) (current?))
                       (send ((refresh-of ctx) key))
                       first
                     ) ;if
                   ) ;response
                  ) ;
              (unless (= 200 (car response))
                (report-error (car response) (kind-of ctx))
              ) ;unless
              (require!
                (<= (bytevector-length (string->utf8 (cdr response))) limit)
              ) ;require!
              (let* ((rows (decode (cdr response)))
                     (ids (map (lambda (row) (json-ref row "id")) (vector->list rows)))
                    ) ;
                (require!
                  (and (<= (length ids) 4096)
                    (every nonempty? ids)
                    (= (length ids) (length (delete-duplicates ids)))
                  ) ;and
                ) ;require!
                (locked dir (lambda () (require! (current?)) (commit! rows current?)))
              ) ;let*
            ) ;let*
          ) ;let
        ) ;lambda
      ) ;guard-catalog
    ) ;define
  ) ;begin
) ;define-library
