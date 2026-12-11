(define-library (liii pi code config model-catalog-sync)
  (export pi-sync-model-catalog!)
  (import (scheme base)
    (liii pi ai config runtime)
    (liii pi code config catalog-commit)
    (liii pi code config oauth-hook)
  ) ;import
  (begin
    (define* (pi-sync-model-catalog! dir
               cfg
               (http #f)
               (access #f)
               (refresh #f)
               (write! #f)
               (session #f)
             ) ;pi-sync-model-catalog!
      (let ((local (pi-cfg-merge cfg '((provider . "gfcode-go-cn")
                                       (oauth-store . #f)))))
        (%sync-catalog! dir
          (or access (lambda () ((pi-make-request-oauth-key-hook '() dir #f) local)))
          (or refresh (lambda (key) ((pi-make-refresh-oauth-hook '() dir) local key)))
          http
          write!
          session
        ) ;%sync-catalog!
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
