(define-library (liii pi ai models remote qwen-token-plan-cn)
  (export %qwen-decode %qwen-url)
  (import (scheme base) (liii json) (liii list) (liii string))
  (begin
    (define %qwen-url
      "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1/models"
    ) ;define
    (define (nonblank? value)
      (and (string? value) (not (string-null? (string-trim-both value))))
    ) ;define
    (define (require! ok)
      (unless ok
        (error 'catalog-error "Invalid or incomplete Qwen Token Plan model catalog")
      ) ;unless
    ) ;define
    ;; DashScope compatible-mode rows only carry identity fields. Keep the
    ;; provider protocol, address and thinking format local, never remote.
    (define (thinking id)
      (let ((middle
              (cond ((equal? id "qwen4-max") "high")
                    ((member id '("qwen3.8-max" "qwen3.8-flash")) "medium")
                    (else #f)
              ) ;cond
            ) ;middle
           ) ;
        (if middle
          `(("reasoning" . true)
            ("thinkingLevelMap"
             ("off" . "off")
             ("low" . "low")
             (,middle . ,middle)
             ("xhigh" . "xhigh")))
          '()
        ) ;if
      ) ;let
    ) ;define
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
           ("supportsReasoningEffort" . #t))
          ,@(thinking id))
      ) ;let
    ) ;define
    (define (%qwen-decode text)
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
  ) ;begin
) ;define-library
