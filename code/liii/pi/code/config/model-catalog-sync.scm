(define-library (liii pi code config model-catalog-sync)
  (export pi-sync-model-catalog! %catalog-kind %catalog-ready? %sync-provider!
    %catalog-strategies %provider-key-context
  ) ;export
  (import (scheme base)
    (scheme process-context)
    (scheme file)
    (liii json)
    (liii path)
    (liii pi ai config runtime)
    (liii pi code config models-http-list models-public sync)
    (liii pi code config catalog-commit)
    (liii pi code config oauth-hook)
  ) ;import
  (begin
    (define (%provider-key-context dir provider env-name)
      (%key-context (lambda () (and env-name (get-environment-variable env-name)))
        (lambda ()
          (let* ((p (path->string (path-join dir "auth.json")))
                 (auth (and (file-exists? p) (string->json (path-read-text p))))
                 (entry (and auth (json-contains-key? auth provider) (json-ref auth provider)))
                ) ;
            (and (json-object? entry)
              (equal? (json-ref-string entry "type" "") "api_key")
              (json-ref-string entry "key" "")
            ) ;and
          ) ;let*
        ) ;lambda
      ) ;%key-context
    ) ;define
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
          (or refresh (lambda (key) ((pi-make-refresh-oauth-hook '() dir #f) local key)))
          http
          write!
          session
        ) ;%sync-catalog!
      ) ;let
    ) ;define*
    (define (go-ready? dir)
      (not
        (pi-go-oauth-login-message
          (pi-sync-oauth-refresh-hook `((provider . "gfcode-go-cn")
                                        (config-dir . ,dir)))
          dir
        ) ;pi-go-oauth-login-message
      ) ;not
    ) ;define
    (define %catalog-strategies
      (make-parameter (list (list "gfcode-go-cn" 'oauth go-ready? pi-sync-model-catalog!))
      ) ;make-parameter
    ) ;define
    (define (%catalog-kind provider)
      (let ((s (assoc provider (%catalog-strategies))))
        (and s (cadr s))
      ) ;let
    ) ;define
    (define (%catalog-ready? dir provider kind)
      (let ((s (assoc provider (%catalog-strategies))))
        (and s
          (eq? kind (cadr s))
          (catch #t (lambda () ((caddr s) dir)) (lambda args #f))
        ) ;and
      ) ;let
    ) ;define
    (define (%sync-provider! dir cfg provider kind)
      (let ((s (assoc provider (%catalog-strategies))))
        (unless (and s (eq? kind (cadr s)))
          (error 'catalog-error "Unsupported model catalog")
        ) ;unless
        ((cadddr s) dir cfg)
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
