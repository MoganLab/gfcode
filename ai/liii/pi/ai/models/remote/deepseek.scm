(define-library (liii pi ai models remote deepseek)
  (export %deepseek-decode %deepseek-url)
  (import (scheme base)
    (liii json)
    (liii list)
    (liii string)
    (liii pi ai thinking)
  ) ;import
  (begin
    (define %deepseek-url "https://api.deepseek.com/models")
    (define (nonblank? value)
      (and (string? value) (not (string-null? (string-trim-both value))))
    ) ;define
    (define (require! ok)
      (unless ok
        (error 'catalog-error "Invalid or incomplete DeepSeek model catalog")
      ) ;unless
    ) ;define
    (define (optional obj key project)
      (if (json-contains-key? obj key) (project (json-ref obj key)) '())
    ) ;define
    (define (limit-field name)
      (lambda (n)
        (require! (and (integer? n) (exact? n) (> n 0)))
        (list (cons name n))
      ) ;lambda
    ) ;define
    (define (inputs values)
      (require!
        (and (vector? values)
          (every (lambda (s) (member s '("text" "image"))) (vector->list values))
        ) ;and
      ) ;require!
      (list (cons "input" values))
    ) ;define
    (define (thinking effort)
      (let ((levels (json-ref effort "supported_levels")))
        (require! (and (vector? levels) (every nonblank? (vector->list levels))))
        ;; supported_levels describes enabled thinking only. Keep the local off target.
        (let ((supported
                (filter (lambda (s) (member s (cdr pi-thinking-levels))) (vector->list levels))
              ) ;supported
             ) ;
          `(("reasoning" . ,(if (pair? supported) 'true 'false))
            ("thinkingLevelMap"
             ("off" . "disabled")
             ,@(map (lambda (s) (cons s s)) supported)))
        ) ;let
      ) ;let
    ) ;define
    (define (project obj)
      (let ((id (json-ref obj "id")) (name (json-ref obj "name")))
        (require!
          (and (equal? (json-ref obj "object") "model")
            (nonblank? id)
            (nonblank? (json-ref obj "owned_by"))
            (or (not (json-contains-key? obj "name")) (string? name))
          ) ;and
        ) ;require!
        (append `(("id" . ,id) ("name" . ,(if (nonblank? name) name id)))
          (optional obj "context_window" (limit-field "contextWindow"))
          (optional obj "max_output_tokens" (limit-field "maxTokens"))
          (optional obj "input_modalities" inputs)
          (optional obj "effort" thinking)
        ) ;append
      ) ;let
    ) ;define
    (define (%deepseek-decode text)
      (let* ((obj (string->json text)) (rows (json-ref obj "data")))
        (require!
          (and (equal? (json-ref obj "object") "list")
            (vector? rows)
            (every (lambda (key) (member (json-ref obj key) '(() null false #f
                                                              "")))
              '("has_more" "truncated" "next_cursor" "next_page" "next")
            ) ;every
            (or (not (json-contains-key? obj "total"))
              (equal? (json-ref obj "total") (vector-length rows))
            ) ;or
          ) ;and
        ) ;require!
        (list->vector (map project (vector->list rows)))
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
