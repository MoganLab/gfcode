;; Fresh process: enable only the fixture strategy, with no prior catalog state.
(import (scheme base)
  (scheme process-context)
  (liii json)
  (liii pi code config user-models)
  (liii pi code config models-http-list models-public source)
) ;import
(let* ((args (reverse (command-line))) (dir (cadr args)) (expected (car args)))
  (parameterize ((%file-first-providers '("google")))
    (unless (pi-user-model-exists? dir "google" expected)
      (error "unexpected catalog after restart")
    ) ;unless
  ) ;parameterize
) ;let*
