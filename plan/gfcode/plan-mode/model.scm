(define-library (gfcode plan-mode model)
  (export plan-model-chain)
  (import (scheme base)
    (only (liii list) find)
    (liii pi code all-in-one loader)
    (liii pi code all-in-one types)
    (gfcode plan-mode state)
  ) ;import
  (begin
    (define (plan-model-chain state dir)
      (let* ((id (cond ((planning? state) "best") ((executing? state) "fast") (else #f)))
             (cfg (and id dir (all-in-one-load-config dir)))
             (chain
               (and cfg
                 (find (lambda (c) (equal? (chain-def-id c) id)) (all-in-one-cfg-chains cfg))
               ) ;and
             ) ;chain
            ) ;
        (and chain (pair? (chain-def-nodes chain)) id)
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
