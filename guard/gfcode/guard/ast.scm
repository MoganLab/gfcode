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
      (if (sh-guard-has-glob? ast)
        (make-sh-guard-block "gfsh: pathname expansion (globbing) is not supported; quote or escape the pattern to pass it literally"
          "block.globbing"
        ) ;make-sh-guard-block
        (sh-guard-decide-invocations (sh-guard-walk ast cwd) policy cwd)
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
