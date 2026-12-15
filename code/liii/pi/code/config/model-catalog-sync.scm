(define-library (liii pi code config model-catalog-sync)
  (export pi-sync-model-catalog! %catalog-kind %catalog-ready? %sync-provider!
    %catalog-stamp %catalog-key-stamp %catalog-login-stamp %sync! %kimi-http
    %deepseek-http %qwen-http %minimax-http %deepseek-replace! %qwen-replace!
  ) ;export
  (import (scheme base)
    (liii path)
    (liii os)
    (liii time)
    (liii pi ai providers registry)
    (liii pi ai models remote)
    (liii pi ai auth oauth site)
    (liii pi code config catalog credentials)
    (liii pi code config catalog writer)
    (liii pi code config catalog gfcode-go-cn)
  ) ;import
  (begin
    (define %kimi-http (make-parameter #f))
    (define %deepseek-http (make-parameter #f))
    (define %qwen-http (make-parameter #f))
    (define %minimax-http (make-parameter #f))
    (define %deepseek-replace! (make-parameter %rename!))
    (define %qwen-replace! (make-parameter %rename!))
    (define (reject msg)
      (error 'catalog-error msg)
    ) ;define
    (define (locked dir thunk)
      (let ((p (path-join dir ".model-catalog-commit")))
        (let loop
          ((attempts 100))
          (cond
           ((catch #t (lambda () (mkdir (path->string p))) (lambda args #f))
            ;; Catch inside dynamic-wind so cleanup cannot replace the pending error.
            (let ((result
                    (dynamic-wind (lambda () #f)
                      (lambda () (catch #t thunk (lambda args 'commit-error)))
                      (lambda () (rmdir (path->string p)))
                    ) ;dynamic-wind
                  ) ;result
                 ) ;
              (if (eq? result 'commit-error)
                (reject "Catalog preflight failed; retry sync")
                result
              ) ;if
            ) ;let
           ) ;
           ((zero? attempts) (reject "Catalog busy; retry later"))
           (else (sleep 0.02) (loop (- attempts 1)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define
    (define (guard-catalog thunk)
      (let ((result
              (catch #t
                thunk
                (lambda (tag . args)
                  (cond ((eq? tag 'catalog-error) (caar args))
                        ((eq? tag 'model-write-error) "Model file preflight failed")
                        (else "Catalog preflight failed; retry sync")
                  ) ;cond
                ) ;lambda
              ) ;catch
            ) ;result
           ) ;
        (if (string? result) (reject result) result)
      ) ;let
    ) ;define
    (define (%sync! dir ctx provider site commit! http)
      (define (fetch)
        (pi-fetch-remote-models provider
          (kind-of ctx)
          (access-of ctx)
          (capture-of ctx)
          (refresh-of ctx)
          site
          http
        ) ;pi-fetch-remote-models
      ) ;define
      (define (commit rows current?)
        (locked dir
          (lambda () (unless (current?) (reject "Login changed")) (commit! rows current?))
        ) ;locked
      ) ;define
      (guard-catalog (lambda () (call-with-values fetch commit)))
    ) ;define

    (define* (pi-sync-model-catalog! dir
               cfg
               (http #f)
               (access #f)
               (refresh #f)
               (write! #f)
               (session #f)
             ) ;pi-sync-model-catalog!
      (let ((site (pi-oauth-site dir)) (d (path->string (path dir))))
        (%sync! dir
          (%go-context dir site access refresh session)
          "gfcode-go-cn"
          site
          (lambda (rows current?)
            (if write! (write! d rows) (%go-write! d rows :complete? #t :current? current?))
          ) ;lambda
          http
        ) ;%sync!
      ) ;let
    ) ;define*
    (define* (%catalog-kind provider (dir #f))
      (let ((kinds (pi-provider-catalog-kinds provider)))
        (cond ((null? kinds) #f)
              ((equal? provider "gfcode-go-cn") 'oauth)
              ((not dir) kinds)
              (else
                (let loop
                  ((rest kinds))
                  (cond ((null? rest) #f)
                        ((%catalog-ready? dir provider (car rest)) (car rest))
                        (else (loop (cdr rest)))
                  ) ;cond
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define*
    (define* (%sync-provider! dir cfg provider kind (expected (%catalog-stamp dir provider)))
      (define (strict http replace!)
        (%sync! dir
          (%catalog-context dir provider kind expected)
          provider
          #f
          (lambda (rows valid?)
            (%write-models! dir
              provider
              %display-name
              (lambda args #t)
              valid?
              rows
              :replace!  replace!
              :complete? 'strict
            ) ;%write-models!
          ) ;lambda
          http
        ) ;%sync!
      ) ;define
      (unless (memq kind (pi-provider-catalog-kinds provider))
        (reject "Unsupported model catalog")
      ) ;unless
      (cond
       ((equal? provider "gfcode-go-cn")
        (unless (and expected (equal? expected (%catalog-stamp dir provider)))
          (reject "Login changed")
        ) ;unless
        (pi-sync-model-catalog! dir cfg)
       ) ;
       ((equal? provider "kimi-coding") (strict (%kimi-http) %rename!))
       ((equal? provider "deepseek") (strict (%deepseek-http) (%deepseek-replace!)))
       ((equal? provider "qwen-token-plan-cn") (strict (%qwen-http) (%qwen-replace!)))
       ((equal? provider "minimax-cn") (strict (%minimax-http) %rename!))
       (else (reject "Unsupported model catalog"))
      ) ;cond
    ) ;define*
  ) ;begin
) ;define-library
