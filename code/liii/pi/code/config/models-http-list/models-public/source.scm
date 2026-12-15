(define-library (liii pi code config models-http-list models-public source)
  (export %source-models %source-relative-name)
  (import (scheme base)
    (liii json)
    (liii list)
    (liii path)
    (only (liii pi ai providers registry) pi-provider-catalog?)
    (liii pi code config models-http-list models-public writer)
  ) ;import
  (begin
    (define (source-root dir provider)
      (%existing-dir
        (catch 'file-not-found-error
          (lambda () (%existing-dir (path->string (path dir)) "models"))
          (lambda args #f)
        ) ;catch
        provider
      ) ;%existing-dir
    ) ;define
    (define (%source-relative-name dir provider id)
      (and (pi-provider-catalog? provider)
        (let* ((root (source-root dir provider))
               (entry
                 (and root (find (lambda (e) (equal? (cdr e) id)) (%strict-entries root)))
               ) ;entry
              ) ;
          (and entry (string-append "models/" provider "/" (car entry)))
        ) ;let*
      ) ;and
    ) ;define
    ;; #f 表示其他来源；空列表表示同步目录为空，不能再向其他来源查找。
    (define (%source-models dir provider)
      (and (pi-provider-catalog? provider)
        (let* ((root (source-root dir provider))
               (entries (if root (%strict-entries root) '()))
               (models
                 (filter (lambda (e) (string? (cdr e))) entries)
               ) ;models
              ) ;
          (map
            (lambda (e)
              (let ((obj (string->json (path-read-text (path-join root (car e))))))
                (if (json-contains-key? obj "id")
                  obj
                  (cons (cons "id" (cdr e)) (filter pair? obj))
                ) ;if
              ) ;let
            ) ;lambda
            (sort! models (lambda (a b) (string<? (car a) (car b))))
          ) ;map
        ) ;let*
      ) ;and
    ) ;define
  ) ;begin
) ;define-library
