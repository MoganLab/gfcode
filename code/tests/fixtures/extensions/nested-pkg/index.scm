(define-library (gfcode nested-pkg)
  (import (scheme base))
  (export extension)
  (begin
    (define (extension api . ctx)
      "nested-pkg-loaded"
    ) ;define
  ) ;begin
) ;define-library
