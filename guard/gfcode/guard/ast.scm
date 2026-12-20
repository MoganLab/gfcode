;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard ast)
  (import (scheme base)
    (gfcode guard policy)
    (gfcode guard types)
    (gfcode guard walker)
  ) ;import
  (export sh-guard-check-ast)
  (begin

    (define (sh-guard-check-ast ast cwd policy)
      (sh-guard-decide-invocations (sh-guard-walk ast cwd) policy cwd)
    ) ;define

  ) ;begin
) ;define-library
