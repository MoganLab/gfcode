(define-library (liii pi code config models-http-list models-public source)
  (export %source-models %file-first-providers)
  (import (scheme base)
    (liii json)
    (liii list)
    (liii path)
    (liii path stat)
    (liii string)
    (liii pi code config models-http-list models-public writer)
  ) ;import
  (begin
    ;; Configuration, not a cache: discover files on every catalog rebuild.
    (define %file-first-providers (make-parameter '()))
    (define (scan dir)
      (apply append
        (map
          (lambda (name)
            (let* ((p (path-join dir name)) (st (path-stat (path->string p))))
              (cond ((path-stat-dir? st) (scan (path->string p)))
                    ((and (path-stat-file? st) (string-ends? name ".json")) (list p))
                    (else '())
              ) ;cond
            ) ;let*
          ) ;lambda
          (sort! (%entries dir) string<?)
        ) ;map
      ) ;apply
    ) ;define
    (define (read-model p)
      (let* ((obj (string->json (path-read-text p))) (id (json-ref-string obj "id" "")))
        (when (string=? id "")
          (error "Model file missing id")
        ) ;when
        obj
      ) ;let*
    ) ;define
    (define (%source-models dir provider builtin)
      (and (member provider (%file-first-providers))
        (let* ((base (%existing-dir (path->string (path dir)) "models"))
               (root (%existing-dir base provider))
               (files (if root (scan root) '()))
              ) ;
          (if (null? files) builtin (map read-model files))
        ) ;let*
      ) ;and
    ) ;define
  ) ;begin
) ;define-library
