(define-library (liii pi ai models remote)
  (export pi-fetch-remote-models)
  (import (scheme base)
    (only (srfi srfi-1) delete-duplicates)
    (liii json)
    (liii list)
    (liii pi ai providers registry)
    (liii pi ai models remote http)
    (liii pi ai models remote deepseek)
    (liii pi ai models remote qwen-token-plan-cn)
    (liii pi ai models remote kimi-coding)
    (liii pi ai models remote minimax-cn)
    (liii pi ai models remote gfcode-go-cn)
  ) ;import
  (begin
    (define (reject msg)
      (error 'catalog-error msg)
    ) ;define
    (define (require! ok)
      (unless ok
        (reject "Invalid model catalog")
      ) ;unless
    ) ;define
    (define (nonempty? s)
      (and (string? s) (> (string-length s) 0))
    ) ;define
    (define (report-error status kind)
      (reject
        (case status
         ((401)
          (if (eq? kind 'api-key) "Check the saved API key" "Please sign in again")
         ) ;
         ((403) "No permission to read catalog")
         ((404) "Model catalog endpoint not deployed")
         (else "Catalog unavailable; retry later")
        ) ;case
      ) ;reject
    ) ;define
    (define (fetch kind access capture refresh http url decode)
      (let ((current? #f))
        (define (send token)
          (require! (nonempty? token))
          (set! current? (capture token))
          (require! (current?))
          ((or http %catalog-get) url token)
        ) ;define
        (let* ((key (access))
               (first (send key))
               (response
                 (if (and (= (car first) 401) (eq? kind 'oauth) refresh (current?))
                   (send (refresh key))
                   first
                 ) ;if
               ) ;response
              ) ;
          (unless (= 200 (car response))
            (report-error (car response) kind)
          ) ;unless
          (require!
            (<= (bytevector-length (string->utf8 (cdr response))) %catalog-limit)
          ) ;require!
          (let* ((rows (decode (cdr response)))
                 (ids (map (lambda (row) (json-ref row "id")) (vector->list rows)))
                ) ;
            (require!
              (and (<= (length ids) 4096)
                (every nonempty? ids)
                (= (length ids) (length (delete-duplicates ids)))
              ) ;and
            ) ;require!
            (cons rows current?)
          ) ;let*
        ) ;let*
      ) ;let
    ) ;define
    (define* (pi-fetch-remote-models provider
               kind
               access
               capture
               refresh
               (site #f)
               (http #f)
             ) ;pi-fetch-remote-models
      (define (request url decode)
        (require! (memq kind (pi-provider-catalog-kinds provider)))
        (fetch kind access capture refresh http url decode)
      ) ;define
      (define (dispatch)
        (cond ((equal? provider "deepseek") (request %deepseek-url %deepseek-decode))
              ((equal? provider "qwen-token-plan-cn") (request %qwen-url %qwen-decode))
              ((equal? provider "kimi-coding") (request %kimi-url %kimi-decode))
              ((equal? provider "minimax-cn") (request %minimax-url %minimax-decode))
              ((equal? provider "gfcode-go-cn")
               (require! (nonempty? site))
               (request (%go-url site) %go-decode)
              ) ;
              (else (reject "Unsupported model catalog"))
        ) ;cond
      ) ;define
      (let ((result
              (catch #t
                dispatch
                (lambda (tag . args)
                  (if (eq? tag 'catalog-error)
                    (caar args)
                    "Model catalog update failed; retry later"
                  ) ;if
                ) ;lambda
              ) ;catch
            ) ;result
           ) ;
        (if (string? result) (reject result) (values (car result) (cdr result)))
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
