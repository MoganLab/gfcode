;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core extensions cancel)
  (import (scheme base))
  (export %extension-ui-cancelled-error-tag extension-ui-cancelled-error?)
  (begin

    (define %extension-ui-cancelled-error-tag 'extension-ui-cancelled)

    (define (extension-ui-cancelled-error? err)
      (eq? err %extension-ui-cancelled-error-tag)
    ) ;define

  ) ;begin
) ;define-library
