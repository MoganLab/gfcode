(define-library (liii pi ai api openai-extra-headers)
  (export pi-openai-extra-headers)
  (import (scheme base) (liii string) (liii uuid) (liii pi ai config runtime))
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

    (define* (pi-openai-extra-headers provider config settings (url #f) (session-id #f))
      (let ((extra (and (pair? settings) (assoc 'headers settings))))
        (append (or (pi-cfg-ref config 'headers) '())
          (or (and extra (cdr extra)) '())
          (opencode-headers provider url session-id)
        ) ;append
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
