(define-library (liii pi code config model-catalog-sync)
  (export pi-sync-model-catalog!)
  (import (scheme base)
    (liii path)
    (liii json)
    (liii list)
    (liii os)
    (liii subprocess)
    (liii pi ai auth)
    (liii pi ai config credential)
    (liii pi ai config runtime)
    (liii pi ai auth oauth resolve)
    (liii pi ai auth oauth site)
    (liii pi code config oauth-hook)
    (liii pi code config model-writer)
  ) ;import
  (begin
    (define provider "gfcode-go-cn")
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
    (define (positive-int? x)
      (and (exact-integer? x) (> x 0))
    ) ;define
    (define (field obj key)
      (and (json-contains-key? obj key) (json-ref obj key))
    ) ;define
    (define (optional? obj key pred)
      (or (not (json-contains-key? obj key)) (pred (field obj key)))
    ) ;define
    (define (project obj keys)
      (let ((pairs
              (map (lambda (k) (assoc k obj))
                (filter (lambda (k) (json-contains-key? obj k)) keys)
              ) ;map
            ) ;pairs
           ) ;
        (if (null? pairs) '(()) pairs)
      ) ;let
    ) ;define
    (define (level-map? obj reasoning)
      (and (json-object? obj)
        (every
          (lambda (key)
            (let ((v (json-ref obj key)))
              (and (member key '("off" "minimal" "low" "medium" "high" "xhigh"
                                 "max"))
                (or (json-null? v)
                  (and (nonempty? v) (or (eq? reasoning #t) (equal? key "off")))
                ) ;or
              ) ;and
            ) ;let
          ) ;lambda
          (json-keys obj)
        ) ;every
        (or (eq? reasoning #f)
          (any
            (lambda (key) (and (not (equal? key "off")) (nonempty? (json-ref obj key))))
            (json-keys obj)
          ) ;any
        ) ;or
      ) ;and
    ) ;define
    (define (valid-input? vec)
      (and (vector? vec)
        (member (vector->list vec)
          '(("text") ("image") ("text" "image") ("image" "text"))
        ) ;member
      ) ;and
    ) ;define
    (define (cost obj)
      (let ((keys '("input" "output" "cacheRead" "cacheWrite")))
        (require!
          (and (json-object? obj)
            (every
              (lambda (k) (let ((n (field obj k))) (and (real? n) (>= n 0))))
              keys
            ) ;every
          ) ;and
        ) ;require!
        (project obj keys)
      ) ;let
    ) ;define
    (define (limits obj numbers nested transform)
      (require!
        (and (json-object? obj)
          (every (lambda (k) (optional? obj k positive-int?)) numbers)
        ) ;and
      ) ;require!
      (let ((result (project obj numbers)))
        (if (and nested (json-contains-key? obj nested))
          (cons (cons nested (transform (field obj nested)))
            (if (null? (json-keys result)) '() result)
          ) ;cons
          result
        ) ;if
      ) ;let
    ) ;define
    (define (resize obj)
      (require!
        (optional? obj "jpegQuality" (lambda (n) (and (positive-int? n) (<= n 100))))
      ) ;require!
      (limits obj '("maxWidth" "maxHeight" "maxBytes" "jpegQuality") #f #f)
    ) ;define
    (define (images obj)
      (limits obj '("maxPerMessage" "maxPerRequest") "resize" resize)
    ) ;define
    (define (project-model m)
      (define (v k)
        (field m k)
      ) ;define
      (require!
        (and (json-object? m)
          (equal? (v "object") "model")
          (every (lambda (k) (nonempty? (v k))) '("id" "owned_by" "name"))
          (member (v "api") '("openai-completions" "openai-responses"))
          (json-contains-key? m "reasoning")
          (boolean? (v "reasoning"))
          (level-map? (v "thinkingLevelMap") (v "reasoning"))
          (valid-input? (v "input"))
          (positive-int? (v "contextWindow"))
          (positive-int? (v "maxTokens"))
          (<= (v "maxTokens") (v "contextWindow"))
        ) ;and
      ) ;require!
      (let ((out (project m
                   '("id" "owned_by" "name" "api" "reasoning" "thinkingLevelMap"
                     "input" "contextWindow" "maxTokens")
                 ) ;project
            ) ;out
           ) ;
        (when (json-contains-key? m "cost")
          (set! out (cons (cons "cost" (cost (v "cost"))) out))
        ) ;when
        (if (json-contains-key? m "inputLimits")
          (cons (cons "inputLimits"
                  (limits (v "inputLimits") '("maxRequestBytes") "images" images)
                ) ;cons
            out
          ) ;cons
          out
        ) ;if
      ) ;let
    ) ;define
    (define (decode body)
      (require! (<= (string-length body) limit))
      (let* ((obj (string->json body)) (rows (field obj "data")))
        (require! (and (equal? (field obj "object") "list")
                    (vector? rows)
                    (<= (vector-length rows) 4096)
                  ) ;and
        ) ;require!
        (list->vector (map project-model (vector->list rows)))
      ) ;let*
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
    (define (stamp dir)
      (let ((cred (pi-find-oauth-credential provider (pi-load-auth dir))))
        (and cred
          (list (pi-credential-region cred)
            (pi-credential-access cred)
            (pi-credential-refresh cred)
          ) ;list
        ) ;and
      ) ;let
    ) ;define
    (define (catalog-cfg cfg)
      (pi-cfg-merge cfg `((provider . ,provider) (oauth-store . #f)))
    ) ;define
    (define (report-error status)
      (reject (case status
               ((401) "Please sign in again")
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
    (define*
      (pi-sync-model-catalog! dir
        cfg
        (http get)
        (access (lambda () ((pi-make-request-oauth-key-hook '() dir) (catalog-cfg cfg)))
        ) ;access
        (refresh (lambda (key) ((pi-make-refresh-oauth-hook '() dir) (catalog-cfg cfg) key))
        ) ;refresh
        (write! pi-write-model-files!)
        (session (lambda () (stamp dir)))
      ) ;pi-sync-model-catalog!
      (guard-catalog
        (lambda ()
          (let* ((site (pi-oauth-site dir))
                 (url (string-append site "/api/v1/oauth2/gfcode_models"))
                 (identity #f)
                ) ;
            (define (current?)
              (and (equal? site (pi-oauth-site dir)) (equal? identity (session)))
            ) ;define
            (define (send token)
              (unless (and (nonempty? token) (equal? site (pi-oauth-site dir)))
                (reject "Sign in to the current site")
              ) ;unless
              (set! identity (session))
              (when
                (or (not identity)
                  (and (pair? identity)
                    (not (and (equal? site (car identity)) (equal? token (cadr identity))))
                  ) ;and
                ) ;or
                (reject "Login changed; retry catalog sync")
              ) ;when
              (http url token)
            ) ;define
            (let* ((key (access))
                   (first (send key))
                   (res
                     (if (and (= 401 (car first)) (current?)) (send (refresh key)) first)
                   ) ;res
                  ) ;
              (unless (= 200 (car res))
                (report-error (car res))
              ) ;unless
              (let ((models (decode (cdr res))))
                (locked dir
                  (lambda ()
                    (unless (current?)
                      (reject "Login changed; retry catalog sync")
                    ) ;unless
                    (write! (path->string (path dir)) models)
                  ) ;lambda
                ) ;locked
              ) ;let
            ) ;let*
          ) ;let*
        ) ;lambda
      ) ;guard-catalog
    ) ;define*
  ) ;begin
) ;define-library
