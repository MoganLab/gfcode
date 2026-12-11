(define-library (liii pi code config models-http-list models-public source)
  (export %source-models %file-first-providers)
  (import (scheme base)
    (liii json)
    (liii list)
    (liii path)
    (liii pi code config models-http-list models-public writer)
  ) ;import
  (begin
    (define %file-first-providers (make-parameter '("kimi-coding")))
    (define (%source-models dir provider builtin)
      (and (member provider (%file-first-providers))
        (let* ((base
                 (catch 'file-not-found-error
                   (lambda () (%existing-dir (path->string (path dir)) "models"))
                   (lambda args #f)
                 ) ;catch
               ) ;base
               (root (%existing-dir base provider))
               (entries (if root (%strict-entries root) '()))
               (models
                 (filter (lambda (e) (string? (cdr e))) entries)
               ) ;models
              ) ;
          (if (null? models)
            builtin
            (map
              (lambda (e)
                (let ((obj (string->json (path-read-text (path-join root (car e))))))
                  (if (json-contains-key? obj "id") obj (cons (cons "id" (cdr e)) obj))
                ) ;let
              ) ;lambda
              (sort! models (lambda (a b) (string<? (car a) (car b))))
            ) ;map
          ) ;if
        ) ;let*
      ) ;and
    ) ;define
  ) ;begin
) ;define-library
