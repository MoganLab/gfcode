(define-library (liii pi ai models remote gfcode-go-cn)
  (export %go-decode %go-url)
  (import (scheme base) (liii json) (liii list) (liii string))
  (begin
    (define (%go-url site)
      (string-append site "/api/v1/oauth2/gfcode_models")
    ) ;define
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
          (every (lambda (k) (nonempty? (v k))) '("id" "name"))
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
                   '("id" "name" "api" "reasoning" "thinkingLevelMap" "input"
                     "contextWindow" "maxTokens")
                 ) ;project
            ) ;out
           ) ;
        ;; 写入器用 json-set 替换已有键；预留本地 schema，绝不复制服务端的值。
        (set! out (cons '("$schema" . null) out))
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
    (define (last-page? obj)
      (define (no-cursor? key)
        (let ((value (field obj key)))
          (or (not value) (json-null? value) (equal? value ""))
        ) ;let
      ) ;define
      (and (not (field obj "has_more"))
        (every no-cursor? '("next_cursor" "next" "next_page"))
      ) ;and
    ) ;define
    (define (%go-decode body)
      (let* ((obj (string->json body)) (rows (field obj "data")))
        (require! (and (equal? (field obj "object") "list")
                    (last-page? obj)
                    (vector? rows)
                    (<= (vector-length rows) 4096)
                  ) ;and
        ) ;require!
        (list->vector (map project-model (vector->list rows)))
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
