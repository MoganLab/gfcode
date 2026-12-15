;; Fresh process: no prior catalog state, including after removal of the last file.
(import (scheme base)
  (scheme process-context)
  (liii json)
  (liii pi code config user-models)
) ;import
(let* ((args (reverse (command-line)))
       (dir (cadr args))
       (expected (car args))
       (models (pi-user-provider-models dir "deepseek"))
      ) ;
  (unless
    (equal? (map (lambda (m) (json-ref m "id")) models)
      (if (equal? expected "") '() (list expected))
    ) ;equal?
    (error "unexpected catalog after restart")
  ) ;unless
) ;let*
