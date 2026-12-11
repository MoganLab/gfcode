;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License.

(define-library (liii pi ai api endpoint-query)
  (import (scheme base) (liii uri))
  (export pi-endpoint-with-model-query)
  (begin
    (define (pi-endpoint-with-model-query url provider model-id)
      (if (equal? provider "gfcode-go-cn")
        (uri->string (uri-without-query-param (make-uri url) "model"))
        url
      ) ;if
    ) ;define
  ) ;begin
) ;define-library
