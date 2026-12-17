(define-library (liii pi ai models remote deepseek)
  (export %deepseek-decode %deepseek-url)
  (import (scheme base) (liii json) (liii list) (liii string))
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
    (define (project obj)
      (let ((id (json-ref obj "id")) (name (json-ref obj "name")))
        (require!
          (and (equal? (json-ref obj "object") "model")
            (nonblank? id)
            (nonblank? (json-ref obj "owned_by"))
            (or (not (json-contains-key? obj "name")) (string? name))
          ) ;and
        ) ;require!
        `(("id" . ,id)
          ("name" . ,(if (nonblank? name) name id))
          ("contextWindow" . 1000000)
          ("maxTokens" . 384000)
          ("input" . #("text"))
          ("reasoning" . true)
          ("thinkingLevelMap"
           ("off" . "disabled")
           ("low" . "low")
           ("high" . "high")))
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
