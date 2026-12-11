(define-library (liii pi code config model-writer)
  (export pi-write-model-files!)
  (import (scheme base)
    (scheme file)
    (liii pi code config models-http-list gfcode-go-cn)
    (liii pi code config models-http-list models-public writer)
  ) ;import
  (begin
    (define* (pi-write-model-files! config-dir
               models
               (replace! %rename!)
               (clean! delete-file)
               (complete? #f)
             ) ;pi-write-model-files!
      (%go-write! config-dir models replace! clean! complete?)
    ) ;define*
  ) ;begin
) ;define-library
