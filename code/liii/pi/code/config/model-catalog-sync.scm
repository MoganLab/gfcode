(define-library (liii pi code config model-catalog-sync)
  (export pi-sync-model-catalog! %catalog-kind %catalog-ready? %sync-provider!
    %catalog-strategies %provider-key-context %catalog-stamp %catalog-key-stamp
  ) ;export
  (import (scheme base)
    (liii hashlib)
    (liii string)
    (liii pi ai config runtime)
    (liii pi code config models-http-list models-public sync)
    (liii pi code config catalog-commit)
    (liii pi code config models-http-list kimi-coding)
    (liii pi code config models-http-list deepseek)
    (liii pi code config models-http-list qwen-token-plan-cn)
    (liii pi code config oauth kimi-coding)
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
      (make-parameter (list (list "gfcode-go-cn" 'oauth go-ready? pi-sync-model-catalog!)
                        (list "kimi-coding" '(oauth api-key) %kimi-ready? %kimi-sync!)
                        (list "deepseek" '(api-key) %deepseek-ready? %deepseek-sync!)
                        (list "qwen-token-plan-cn" '(api-key) %qwen-ready? %qwen-sync!)
                      ) ;list
      ) ;make-parameter
    ) ;define
    (define (%catalog-stamp dir provider)
      (cond ((equal? provider "kimi-coding") (%kimi-stamp (%kimi-disk dir)))
            ((equal? provider "deepseek") (%deepseek-stamp dir))
            ((equal? provider "qwen-token-plan-cn") (%qwen-stamp dir))
            (else #f)
      ) ;cond
    ) ;define
    ;; Bind login jobs to the submitted value, not a later read of auth.json.
    (define (%catalog-key-stamp provider key)
      (let ((literal (string-trim-both key)))
        (cond ((equal? provider "kimi-coding") (%kimi-key-stamp literal))
              ((equal? provider "deepseek") (sha256 literal))
              ((equal? provider "qwen-token-plan-cn") (sha256 literal))
              (else #f)
        ) ;cond
      ) ;let
    ) ;define
    (define* (%catalog-kind provider (dir #f))
      (let ((s (assoc provider (%catalog-strategies))))
        (and s
          (if (and dir (pair? (cadr s)))
            (let loop
              ((kinds (cadr s)))
              (and (pair? kinds)
                (if (%catalog-ready? dir provider (car kinds)) (car kinds) (loop (cdr kinds)))
              ) ;and
            ) ;let
            (cadr s)
          ) ;if
        ) ;and
      ) ;let
    ) ;define*
    (define (%catalog-ready? dir provider kind)
      (let ((s (assoc provider (%catalog-strategies))))
        (and s
          (catch #t
            (lambda ()
              (if (pair? (cadr s))
                (and (memq kind (cadr s)) ((caddr s) dir kind))
                (and (eq? kind (cadr s)) ((caddr s) dir))
              ) ;if
            ) ;lambda
            (lambda args #f)
          ) ;catch
        ) ;and
      ) ;let
    ) ;define
    (define* (%sync-provider! dir cfg provider kind (expected (%catalog-stamp dir provider)))
      (let ((s (assoc provider (%catalog-strategies))))
        (unless
          (and s (if (pair? (cadr s)) (memq kind (cadr s)) (eq? kind (cadr s))))
          (error 'catalog-error "Unsupported model catalog")
        ) ;unless
        (if (pair? (cadr s)) ((cadddr s) dir cfg kind expected) ((cadddr s) dir cfg))
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
