(define-library (liii pi ai api openai-extra-headers)
  (export pi-openai-extra-headers)
  (import (scheme base)
    (scheme char)
    (liii list)
    (liii string)
    (liii uri)
    (liii uuid)
    (liii pi ai config runtime)
  ) ;import
  (begin
    ;; 只有 Completions 传入 URL；Responses 的会话头由其 builder 处理。
    (define (opencode-headers provider url session-id)
      (if
        (and (string? url)
          (or (string-contains? url "opencode.ai")
            (member provider '("opencode" "opencode-go"))
          ) ;or
        ) ;and
        (list
          (cons "x-opencode-session"
            (if (and (string? session-id) (not (string-null? session-id)))
              session-id
              (uuid4)
            ) ;if
          ) ;cons
        ) ;list
        '()
      ) ;if
    ) ;define

    (define (model-header? h)
      (and (pair? h) (string? (car h)) (string-ci=? (car h) "model"))
    ) ;define

    (define* (pi-openai-extra-headers provider
               model-id
               config
               settings
               (url #f)
               (session-id #f)
             ) ;pi-openai-extra-headers
      (let* ((extra (and (pair? settings) (assoc 'headers settings)))
             (headers
               (append (or (pi-cfg-ref config 'headers) '())
                 (or (and extra (cdr extra)) '())
                 (opencode-headers provider url session-id)
               ) ;append
             ) ;headers
            ) ;
        (cond ((not (equal? provider "gfcode-go-cn")) headers)
              ((not (and (string? model-id) (not (string-null? model-id))))
               (error 'model-id-error "Expected a non-empty gfcode-go-cn model ID")
              ) ;
              (else
                (cons (cons "model" (uri-encode model-id))
                  (filter (lambda (h) (not (model-header? h))) headers)
                ) ;cons
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
