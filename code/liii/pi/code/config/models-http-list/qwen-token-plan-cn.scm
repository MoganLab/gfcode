(define-library (liii pi code config models-http-list qwen-token-plan-cn)
  (export %qwen-sync! %qwen-ready? %qwen-stamp %qwen-http %qwen-replace!)
  (import (scheme base)
    (liii hashlib)
    (liii json)
    (liii list)
    (liii path)
    (liii string)
    (liii pi ai auth storage)
    (liii pi code config models-http-list models-public sync)
    (liii pi code config models-http-list models-public writer)
  ) ;import
  (begin
    (define %qwen-http (make-parameter #f))
    (define %qwen-replace! (make-parameter %rename!))
    (define (nonblank? value)
      (and (string? value) (not (string-null? (string-trim-both value))))
    ) ;define
    ;; Only literal API keys saved for this provider, never inference fallbacks.
    (define (%qwen-stamp dir)
      (let* ((auth (pi-auth-read-json (path-join dir "auth.json")))
             (entry (and (json-object? auth) (json-ref auth "qwen-token-plan-cn")))
             (key (and (json-object? entry) (json-ref entry "key")))
            ) ;
        (and (nonblank? key)
          (equal? (json-ref entry "type") "api_key")
          (not (string-contains? key "$"))
          (not (string-starts? key "!"))
          (every (lambda (c) (< 32 (char->integer c) 127)) (string->list key))
          (sha256 key)
        ) ;and
      ) ;let*
    ) ;define
    (define (%qwen-ready? dir kind)
      (and (eq? kind 'api-key) (%qwen-stamp dir) #t)
    ) ;define
    (define (require! ok)
      (unless ok
        (error 'catalog-error "Invalid or incomplete Qwen Token Plan model catalog")
      ) ;unless
    ) ;define
    ;; DashScope compatible-mode rows only carry identity fields. Keep the
    ;; provider protocol, address and thinking format local, never remote.
    (define (project obj)
      (let ((id (json-ref obj "id")) (name (json-ref obj "name")))
        (require!
          (and (equal? (json-ref obj "object") "model")
            (nonblank? id)
            (nonblank? (json-ref obj "owned_by"))
            (or (not (json-contains-key? obj "name")) (string? name))
          ) ;and
        ) ;require!
        `(("id" . ,id)
          ("name" . ,(if (nonblank? name) name id))
          ("api" . "openai-completions")
          ("baseUrl"
           . "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1")
          ("compat"
           ("thinkingFormat" . "qwen")
           ("supportsReasoningEffort" . #t)))
      ) ;let
    ) ;define
    (define (decode text)
      (let* ((obj (string->json text)) (rows (json-ref obj "data")))
        (require!
          (and (equal? (json-ref obj "object") "list")
            (vector? rows)
            (every (lambda (key) (member (json-ref obj key) '(() null false #f
                                                              "")))
              '("has_more" "truncated" "next_cursor" "next_page" "next")
            ) ;every
            (or (not (json-contains-key? obj "total"))
              (equal? (json-ref obj "total") (vector-length rows))
            ) ;or
          ) ;and
        ) ;require!
        (list->vector (map project (vector->list rows)))
      ) ;let*
    ) ;define
    (define (%qwen-sync! dir cfg kind expected)
      (define (current?)
        (and expected (equal? expected (%qwen-stamp dir)))
      ) ;define
      (unless (and (eq? kind 'api-key) (current?))
        (error 'catalog-error "Saved Qwen Token Plan login changed or unavailable")
      ) ;unless
      (%sync! dir
        (%provider-key-context dir "qwen-token-plan-cn" #f current?)
        '(api-key)
        "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1/models"
        decode
        (lambda (rows valid?)
          (%write-models! dir
            "qwen-token-plan-cn"
            %display-name
            (lambda args #t)
            valid?
            rows
            :replace!  (%qwen-replace!)
            :complete? 'strict
          ) ;%write-models!
        ) ;lambda
        (%qwen-http)
      ) ;%sync!
    ) ;define
  ) ;begin
) ;define-library
