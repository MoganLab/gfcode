(define-library (liii pi ai api openai-extra-headers)
  (export pi-openai-extra-headers pi-openai-user-agent)
  (import (scheme base) (liii string) (liii uuid) (liii pi ai config runtime))
  (begin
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

    (define (pi-openai-user-agent config)
      (let ((version (pi-cfg-ref config 'gfcode-version #f)))
        (if (and (string? version) (not (string-null? version)))
          (string-append "gfcode/" version)
          "gfcode"
        ) ;if
      ) ;let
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
