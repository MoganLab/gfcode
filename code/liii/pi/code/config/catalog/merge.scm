(define-library (liii pi code config catalog merge)
  (export %merge-model %model-text)
  (import (scheme base) (liii json) (liii list) (liii hash-table))
  (begin
    (define protected '("contextWindow" "maxTokens" "thinkingLevelMap"))

    ;; json-set only replaces an existing key. Never append a second copy.
    (define (put row key value)
      (if (json-contains-key? row key)
        (json-set row key value)
        (cons (cons key value) row)
      ) ;if
    ) ;define

    (define (inherit row old keys)
      (let loop
        ((rest keys) (result row))
        (if (null? rest)
          result
          (let ((key (car rest)))
            (loop (cdr rest)
              (if (json-contains-key? old key) (put result key (json-ref old key)) result)
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; A failed cleanup can leave multiple paths for one Go ID. Compare only
    ;; the protected keys, including presence, ignoring JSON object key order.
    (define (signature old)
      (map
        (lambda (key)
          (and (json-contains-key? old key)
            (json->string (json-ref old key) :sort-keys #t)
          ) ;and
        ) ;lambda
        protected
      ) ;map
    ) ;define

    (define (previous files target others)
      (define (lookup rel)
        (hash-table-ref/default files rel #f)
      ) ;define
      (or (lookup target)
        (and (pair? others)
          (let ((first (lookup (car others))))
            (when (pair? (cdr others))
              (let ((expected (signature first)))
                (unless
                  (every
                    (lambda (rel) (equal? expected (signature (lookup rel))))
                    (cdr others)
                  ) ;every
                  (error 'model-write-error "Conflicting local model copies")
                ) ;unless
              ) ;let
            ) ;when
            first
          ) ;let
        ) ;and
      ) ;or
    ) ;define

    (define (limit row key)
      (and (json-contains-key? row key)
        (let ((n (json-ref row key)))
          (unless (and (exact-integer? n) (> n 0))
            (error 'model-write-error "Invalid model limit")
          ) ;unless
          n
        ) ;let
      ) ;and
    ) ;define

    (define (valid-map? mapping)
      (and (json-object? mapping)
        (let loop
          ((entries (filter pair? mapping)) (seen '()))
          (or (null? entries)
            (let ((key (caar entries)) (v (cdar entries)))
              (and (not (member key seen))
                (or (json-null? v) (and (string? v) (> (string-length v) 0)))
                (loop (cdr entries) (cons key seen))
              ) ;and
            ) ;let
          ) ;or
        ) ;let
      ) ;and
    ) ;define

    (define (validate row)
      (let ((window (limit row "contextWindow")) (tokens (limit row "maxTokens")))
        (when (and window tokens (> tokens window))
          (error 'model-write-error "Output limit exceeds context window")
        ) ;when
        (when
          (and (json-contains-key? row "thinkingLevelMap")
            (not (valid-map? (json-ref row "thinkingLevelMap")))
          ) ;and
          (error 'model-write-error "Invalid thinking level map")
        ) ;when
        row
      ) ;let
    ) ;define

    (define (%merge-model row mode files target others provider)
      (let ((old (previous files target others)))
        (validate
          (cond ((not old) row)
                ((and (eq? mode 'strict)
                   (member provider '("kimi-coding" "minimax-cn" "deepseek"
                                      "qwen-token-plan-cn"))
                 ) ;and
                 ;; These providers refresh every field except their three user limits.
                 (inherit row old protected)
                ) ;
                ((eq? mode 'strict)
                 (inherit (inherit row old protected)
                   old
                   (if (member provider '("minimax-cn" "qwen-token-plan-cn"))
                     '("api" "baseUrl" "headers" "compat" "reasoning")
                     '("api" "baseUrl" "headers" "compat")
                   ) ;if
                 ) ;inherit
                ) ;
                (else (inherit row old protected))
          ) ;cond
        ) ;validate
      ) ;let
    ) ;define

    (define (%model-text row)
      (json->string (put row "$schema" "https://case-lambda.org/agent/model.schema.json")
        :indent 2
      ) ;json->string
    ) ;define
  ) ;begin
) ;define-library
