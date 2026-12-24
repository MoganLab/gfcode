;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai dispatch)
  (import (scheme base)
    (liii pi ai api anthropic-messages)
    (liii pi ai api google-generative-ai)
    (liii pi ai api openai-completions)
    (liii pi ai api openai-responses)

    (liii pi ai config model-metadata)
    (liii pi ai config runtime)
    (liii pi ai providers registry)
    (liii pi ai transcript)
  ) ;import
  (export pi-request-provider-stream pi-request-provider pi-make-request-config)
  (begin

    (define* (pi-make-request-config provider
               model-id
               api-key
               (base-url #f)
               (provider-api #f)
               (max-tokens 4096)
               (tools '())
               (proxy-url #f)
               (settings '())
               (headers '())
             ) ;pi-make-request-config
      (let* ((p-str (if (symbol? provider) (symbol->string provider) provider))
             (eff-api (or provider-api (pi-provider-api p-str)))
             (eff-base-url (or base-url (pi-provider-base-url p-str) ""))
             (meta (pi-model-metadata (or model-id "")
                     (or model-id "")
                     p-str
                     eff-base-url
                     #f
                     (or max-tokens 4096)
                     #t
                   ) ;pi-model-metadata
             ) ;meta
            ) ;
        (list (cons 'provider p-str)
          (cons 'provider-api eff-api)
          (cons 'model-id model-id)
          (cons 'api-key api-key)
          (cons 'model-meta meta)
          (cons 'tools (or tools '()))
          (cons 'proxy-url proxy-url)
          (cons 'settings (or settings '()))
          (cons 'headers (or headers '()))
        ) ;list
      ) ;let*
    ) ;define*

    (define (%normalize-config config provider api tools)
      (let* ((cfg (if (or (pi-config? config) (pair? config)) config (make-pi-config)))
             (c1 (if (pi-cfg-ref cfg 'provider) cfg (pi-cfg-set cfg 'provider provider)))
             (c2 (if (pi-cfg-ref c1 'provider-api) c1 (pi-cfg-set c1 'provider-api api)))
             (c3 (if (pi-cfg-ref c2 'tools) c2 (pi-cfg-set c2 'tools (or tools '()))))
             (c4 (if (pi-cfg-ref c3 'proxy-url) c3 (pi-cfg-set c3 'proxy-url #f)))
             (c5 (if (pi-cfg-ref c4 'settings) c4 (pi-cfg-set c4 'settings '())))
             (c5h (if (pi-cfg-ref c5 'headers) c5 (pi-cfg-set c5 'headers '())))
             (raw-meta (pi-cfg-ref c5h 'model-meta))
             (c6
               (let ((m
                       (if (pi-model-metadata? raw-meta)
                         raw-meta
                         (pi-model-metadata ""
                           ""
                           provider
                           (or (pi-provider-base-url provider) "")
                           #f
                           4096
                           #t
                         ) ;pi-model-metadata
                       ) ;if
                     ) ;m
                    ) ;
                 (pi-cfg-set c5h 'model-meta m)
               ) ;let
             ) ;c6
            ) ;
        c6
      ) ;let*
    ) ;define

    (define (%prepare-dispatch provider config msgs tools)
      (let* ((cfg-p (pi-cfg-ref config 'provider))
             (eff-provider (or provider cfg-p "google"))
             (eff-p-str (if (symbol? eff-provider) (symbol->string eff-provider) eff-provider)
             ) ;eff-p-str
             (cfg-api (pi-cfg-ref config 'provider-api))
             (api (or cfg-api (pi-provider-api eff-p-str)))
             (eff-config (%normalize-config config eff-p-str api tools))
             (norm-msgs (pi-normalize-transcript msgs eff-config))
            ) ;
        (values api eff-config norm-msgs)
      ) ;let*
    ) ;define

    (define* (pi-request-provider provider
               config
               msgs
               sys-prompt
               tools
               timeout
               (opt-retry #f)
             ) ;pi-request-provider
      (let-values (((api eff-config norm-msgs) (%prepare-dispatch provider config msgs tools)))
        (cond ((string=? api "anthropic-messages")
               (anthropic-request eff-config norm-msgs sys-prompt tools timeout opt-retry)
              ) ;
              ((string=? api "openai-completions")
               (openai-request eff-config norm-msgs sys-prompt tools timeout opt-retry)
              ) ;
              ((string=? api "openai-responses")
               (responses-request eff-config norm-msgs sys-prompt tools timeout opt-retry)
              ) ;
              (else (gemini-request eff-config norm-msgs sys-prompt tools timeout opt-retry))
        ) ;cond
      ) ;let-values
    ) ;define*

    (define (pi-request-provider-stream provider config msgs sys-prompt tools on-ev timeout)
      (let-values (((api eff-config norm-msgs) (%prepare-dispatch provider config msgs tools)))
        (cond ((string=? api "anthropic-messages")
               (anthropic-request-stream eff-config norm-msgs sys-prompt tools on-ev timeout)
              ) ;
              ((string=? api "openai-completions")
               (openai-request-stream eff-config norm-msgs sys-prompt tools on-ev timeout)
              ) ;
              ((string=? api "openai-responses")
               (responses-request-stream eff-config norm-msgs sys-prompt tools on-ev timeout)
              ) ;
              (else (gemini-request-stream eff-config norm-msgs sys-prompt tools on-ev timeout)
              ) ;else
        ) ;cond
      ) ;let-values
    ) ;define
  ) ;begin
) ;define-library
