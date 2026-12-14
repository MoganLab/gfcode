(define-library (liii pi ai api request-headers)
  (export pi-apply-provider-headers)
  (import (scheme base) (scheme char) (liii list) (liii uri))
  (begin
    ;; 每次推理尝试从请求体的原始 ID 生成，不从已有头值推导。
    (define (pi-apply-provider-headers provider model-id headers)
      (cond ((not (equal? provider "gfcode-go-cn")) headers)
            ((not (and (string? model-id) (> (string-length model-id) 0)))
             (error 'model-id-error "Expected a non-empty gfcode-go-cn model ID")
            ) ;
            (else
              (cons (cons "model" (uri-encode model-id))
                (filter
                  (lambda (h) (not (string-ci=? (car h) "model")))
                  headers
                ) ;filter
              ) ;cons
            ) ;else
      ) ;cond
    ) ;define
  ) ;begin
) ;define-library
