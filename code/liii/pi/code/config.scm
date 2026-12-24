;;
;; Ported from @earendil-works/pi-coding-agent (https://github.com/earendil-works/pi)
;; Original work Copyright (c) 2025 Mario Ortiz Manero / Earendil Works
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code config)
  (import (scheme base)
    (scheme process-context)
    (liii string)
    (liii list)
    (liii path)
    (liii os)
    (liii error)
    (liii pi code core tools read)
    (liii pi ai template)
    (liii pi code cli args)
    (liii pi code core tools)
    (liii pi ai auth)
    (liii pi code config oauth-hook)
    (liii pi ai models)
    (liii pi ai models route)
    (liii pi ai thinking)
    (liii pi ai providers registry)
    (liii pi ai config settings)
    (liii pi code config settings)
    (liii pi code config query)
    (liii pi code config base)
    (liii pi code config user-catalog)
    (liii pi code config thinking)
    (liii pi code config headers)
    (liii pi code all-in-one loader)
    (liii pi code core extensions registry)
    (liii pi code core extensions event)
    (liii pi code core extensions types)
  ) ;import
  (export pi-resolve-config-value json-dict-ref pi-get-agent-dir pi-config?
    make-pi-config pi-cfg-ref pi-cfg-set pi-cfg-merge gf-get-config-dir
    pi-cfg-config-dir pi-read-json-file pi-load-settings
    pi-save-default-thinking-level! pi-save-hide-thinking-block!
    pi-save-default-model! pi-model-supports-thinking? pi-cfg-provider-proxy
    pi-model-available-thinking-levels pi-cfg-provider-api
    pi-load-compaction-settings pi-resolve-proxy-url pi-load-auth
    pi-resolve-provider-key pi-resolve-model-metadata pi-resolve-request-headers
    resolve-pi-config resolve-goldpi-config resolve-active-tools
    pi-missing-credential-msg %assert-request-model! augment-pi-config
    pi-sync-oauth-refresh-hook
  ) ;export
  (begin

    (define (pi-cfg-config-dir cfg)
      (or (pi-cfg-ref cfg 'config-dir) (pi-cfg-ref cfg 'agent-dir))
    ) ;define

    (define (pi-provider-proxy models-store provider)
      (let ((entry (and (pair? models-store) (assoc provider models-store))))
        (and entry (let ((pair (assoc "httpProxy" (cdr entry)))) (and pair (cdr pair))))
      ) ;let
    ) ;define

    (define (pi-resolve-effective-proxy cli-proxy models-store provider settings . opt-env)
      (let ((cli
              (and (string? cli-proxy)
                (not (string-null? (string-trim-both cli-proxy)))
                cli-proxy
              ) ;and
            ) ;cli
           ) ;
        (or cli
          (pi-provider-proxy models-store provider)
          (if (pair? opt-env)
            (pi-resolve-proxy-url #f settings (car opt-env))
            (pi-resolve-proxy-url #f settings)
          ) ;if
        ) ;or
      ) ;let
    ) ;define

    (define (pi-resolve-proxy-url cli-proxy settings . opt-env)
      (let* ((env (if (pair? opt-env) (car opt-env) #f))
             (env-https (lookup-env-var "HTTPS_PROXY" env))
             (env-all (lookup-env-var "ALL_PROXY" env))
             (sp (and (pi-settings? settings) (pi-settings-http-proxy settings)))
            ) ;
        (cond
         ((and (string? cli-proxy) (not (string-null? (string-trim-both cli-proxy))))
          cli-proxy
         ) ;
         ((and (string? env-https) (not (string-null? (string-trim-both env-https))))
          env-https
         ) ;
         ((and (string? env-all) (not (string-null? (string-trim-both env-all))))
          env-all
         ) ;
         ((and (string? sp) (not (string-null? (string-trim-both sp)))) sp)
         (else #f)
        ) ;cond
      ) ;let*
    ) ;define

    (define (%effective-base-tools reg tui?)
      (let* ((r (or reg (current-extension-registry) (default-extension-registry)))
             (ext-names (if r (extension-registry-default-tool-names r) '()))
            ) ;
        (fold-right (lambda (name acc) (if (member name acc) acc (cons name acc)))
          '()
          (append PI_DEFAULT_TOOL_NAMES (if tui? '("question") '()) ext-names)
        ) ;fold-right
      ) ;let*
    ) ;define

    (define* (resolve-active-tools parsed-args settings (reg #f) (tui? #f))
      (if (pi-args-ref parsed-args 'no-tools)
        '()
        (let* ((cli-tools (pi-args-ref parsed-args 'tools))
               (cli-exclude (pi-args-ref parsed-args 'exclude-tools))
               (settings-tools (and (pi-settings? settings) (pi-settings-default-tools settings))
               ) ;settings-tools
               (base-tools (%effective-base-tools reg tui?))
               (base-tools
                 (cond
                  ((and (string? cli-tools) (not (string-null? (string-trim-both cli-tools))))
                   (parse-tools-selection cli-tools base-tools)
                  ) ;
                  ((pair? settings-tools)
                   (if
                     (and (string? (car settings-tools))
                       (or (string-starts? (car settings-tools) "+")
                         (string-starts? (car settings-tools) "-")
                       ) ;or
                     ) ;and
                     (parse-tools-selection (string-join settings-tools ",") base-tools)
                     settings-tools
                   ) ;if
                  ) ;
                  (else base-tools)
                 ) ;cond
               ) ;base-tools
              ) ;
          (if
            (and (string? cli-exclude) (not (string-null? (string-trim-both cli-exclude))))
            (exclude-tools-from-list base-tools cli-exclude)
            base-tools
          ) ;if
        ) ;let*
      ) ;if
    ) ;define*

    (define (%make-extension-emitter)
      (lambda (ev-type payload)
        (let ((reg (or (current-extension-registry) (default-extension-registry))))
          (pi-emit! reg ev-type payload)
        ) ;let
      ) ;lambda
    ) ;define

    (define (pi-cfg-provider-api cfg provider . opt-model-id)
      (let* ((catalog (pi-cfg-ref cfg 'models-store '()))
             (entry (and (pair? catalog) (assoc provider catalog)))
             (model-id (and (pair? opt-model-id) (car opt-model-id)))
             (model
               (and model-id
                 (find (lambda (m) (equal? (json-dict-ref m "id" #f) model-id))
                   (pi-catalog-provider-models catalog provider)
                 ) ;find
               ) ;and
             ) ;model
             (model-api (and model (json-dict-ref model "api" #f)))
             (provider-api
               (and (pair? entry)
                 (pair? (cdr entry))
                 (let ((v (assoc "api" (cdr entry))))
                   (and v (cdr v))
                 ) ;let
               ) ;and
             ) ;provider-api
            ) ;
        (or model-api provider-api (pi-provider-api provider))
      ) ;let*
    ) ;define

    (define (pi-cfg-provider-proxy cfg provider)
      (let ((catalog (pi-cfg-ref cfg 'models-store '()))
            (settings (pi-cfg-ref cfg 'settings '()))
            (cli (pi-cfg-ref cfg 'cli-proxy))
           ) ;
        (pi-resolve-effective-proxy cli catalog provider settings)
      ) ;let
    ) ;define

    (define (%resolve-provider-api models-store provider model-id)
      (let* ((p-entry (pi-user-provider-config models-store provider))
             (provider-api (and p-entry (json-dict-ref p-entry "api" #f)))
             (entry
               (and p-entry
                 (find (lambda (m) (equal? (json-dict-ref m "id" #f) model-id))
                   (json-dict-ref p-entry "models" '())
                 ) ;find
               ) ;and
             ) ;entry
             (model-api (and entry (json-dict-ref entry "api" #f)))
            ) ;
        (or model-api provider-api)
      ) ;let*
    ) ;define

    (define (%prepare-default! dir settings tui?)
      (let-values (((p id) (pi-resolve-default-target settings)))
        (cond ((not id) #f)
              ((pi-user-model-exists? dir p id)
               (pi-auto-activate-default-model! dir settings)
               #f
              ) ;
              ((and tui? (pi-provider-catalog? p)) (cons p id))
              (else (error 'pi-config-error (%model-unavailable-message p id)))
        ) ;cond
      ) ;let-values
    ) ;define

    (define* (resolve-pi-config parsed-args (env #f) (tui? #f))
      (let* ((opt-env (if env (list env) '()))
             (env-agent-dir (lookup-env-var "PI_CODING_AGENT_DIR" env))
             (agent-dir (pi-get-session-agent-dir env-agent-dir))
             (config-dir (gf-get-config-dir env-agent-dir))
             (config-dir-str (path->string config-dir))
             (_ (when (not env-agent-dir) (ensure-all-in-one-config! config-dir-str)))
             (settings (pi-load-settings config-dir))
             (cli-p (pi-args-ref parsed-args 'provider))
             (cli-m (pi-args-ref parsed-args 'model))
             (env-gf-m (lookup-env-var "GF_PI_MODEL" env))
             (explicit?
               (any
                 (lambda (s) (and (string? s) (not (string-null? (string-trim-both s)))))
                 (list cli-p cli-m env-gf-m)
               ) ;any
             ) ;explicit?
             (missing (and (not explicit?) (%prepare-default! config-dir-str settings tui?)))
             (models-store (pi-build-user-catalog config-dir-str))
             (cli-proxy (pi-args-ref parsed-args 'proxy))
             (tools (resolve-active-tools parsed-args settings #f tui?))
            ) ;
        (let-values (((provider model-id)
                      (if missing
                        (values (car missing) "")
                        (pi-route-provider-and-model cli-p cli-m settings models-store opt-env)
                      ) ;if
                     ) ;
                    ) ;
          (let* ((proxy-url (if (pair? opt-env)
                              (pi-resolve-effective-proxy cli-proxy
                                models-store
                                provider
                                settings
                                (car opt-env)
                              ) ;pi-resolve-effective-proxy
                              (pi-resolve-effective-proxy cli-proxy models-store provider settings)
                            ) ;if
                 ) ;proxy-url
                 (auth (if (pair? opt-env)
                         (pi-load-auth config-dir (car opt-env))
                         (pi-load-auth config-dir)
                       ) ;if
                 ) ;auth
                 (api-key (pi-resolve-provider-key provider auth (or env '()) config-dir-str))
                 (raw-meta (if (pair? opt-env)
                             (pi-resolve-model-metadata provider model-id models-store (car opt-env))
                             (pi-resolve-model-metadata provider model-id models-store)
                           ) ;if
                 ) ;raw-meta
                 (meta (pi-ensure-catalog-meta raw-meta provider model-id models-store))
                 (cli-thinking (pi-args-ref parsed-args 'thinking-level))
                 (cli-thinking-explicit?
                   (and (string? cli-thinking)
                     (not (string-null? (string-trim-both cli-thinking)))
                   ) ;and
                 ) ;cli-thinking-explicit?
                 (per-model-thinking (and settings (pi-settings-model-thinking-level settings provider model-id))
                 ) ;per-model-thinking
                 (settings-thinking (and settings (pi-settings-default-thinking-level settings)))
                 (available-levels (pi-model-available-thinking-levels models-store provider model-id)
                 ) ;available-levels
                 (thinking-level (pi-resolve-thinking-level cli-thinking
                                   per-model-thinking settings-thinking
                                   available-levels
                                 ) ;pi-resolve-thinking-level
                 ) ;thinking-level
                 (supports-thinking (%model-supports-thinking? models-store provider model-id))
                 (headers (if (pair? opt-env)
                            (pi-resolve-request-headers models-store
                              provider
                              model-id
                              api-key
                              (car opt-env)
                            ) ;pi-resolve-request-headers
                            (pi-resolve-request-headers models-store provider model-id api-key)
                          ) ;if
                 ) ;headers
                ) ;
            (let ((base-cfg (pi-make-base-config agent-dir
                              config-dir
                              provider
                              (%resolve-provider-api models-store provider model-id)
                              api-key
                              model-id
                              meta
                              models-store
                              thinking-level
                              cli-thinking-explicit?
                              supports-thinking
                              cli-proxy
                              proxy-url
                              tools
                              settings
                              headers
                              (if (pi-args-ref parsed-args 'gfsh #t) #t #f)
                              (%make-extension-emitter)
                            ) ;pi-make-base-config
                  ) ;base-cfg
                 ) ;
              (pi-sync-oauth-refresh-hook (if missing (pi-cfg-set base-cfg 'missing-default-model (cdr missing)) base-cfg)
                (or env '())
              ) ;pi-sync-oauth-refresh-hook
            ) ;let
          ) ;let*
        ) ;let-values
      ) ;let*
    ) ;define*

    (define resolve-goldpi-config resolve-pi-config)

    (define (augment-pi-config cfg parsed)
      (let* ((reg (or (current-extension-registry) (default-extension-registry))))
        (fold (lambda (aug c) (aug c parsed)) cfg (extension-registry-augmenters reg))
      ) ;let*
    ) ;define

    (define (%assert-request-model! cfg)
      (let ((provider (pi-cfg-ref cfg 'provider))
            (id (or (pi-cfg-ref cfg 'model-id) ""))
            (store (pi-cfg-ref cfg 'models-store '()))
           ) ;
        (when
          (and (pi-provider-catalog? provider)
            (or (string-null? id) (not (pi-provider-has-model? provider id store)))
          ) ;and
          (error 'pi-config-error (%model-unavailable-message provider id))
        ) ;when
      ) ;let
    ) ;define

    (define (pi-missing-credential-msg cfg)
      (let ((provider (pi-cfg-ref cfg 'provider "google"))
            (api-key (pi-cfg-ref cfg 'api-key))
           ) ;
        (cond ((equal? provider "gfcode-go-cn")
               (pi-go-oauth-login-message cfg (pi-cfg-config-dir cfg))
              ) ;
              ((member provider '("ollama" "all-in-one")) #f)
              ((or (not api-key) (and (string? api-key) (string-null? api-key)))
               (string-append "No credentials found for provider \""
                 provider
                 "\". Use /login to configure authentication."
               ) ;string-append
              ) ;
              (else #f)
        ) ;cond
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
