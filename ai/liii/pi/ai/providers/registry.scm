;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai providers registry)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii alist)
    (liii pi ai providers all-in-one)
    (liii pi ai providers anthropic)
    (liii pi ai providers deepseek)
    (liii pi ai providers google)
    (liii pi ai providers kimi-coding)
    (liii pi ai providers minimax-cn)
    (liii pi ai providers zai-coding-cn)
    (liii pi ai providers ollama)
    (liii pi ai providers opencode)
    (liii pi ai providers qwen-token-plan-cn)
    (liii pi ai providers quota)
  ) ;import
  (export PI_PROVIDERS PI_SUPPORTED_PROVIDERS PI_PROVIDER_BUILTIN_MODELS
    PI_ALL_IN_ONE_PROVIDER PI_ALL_IN_ONE_BUILTIN_MODELS pi-provider-record
    pi-provider-api pi-provider-base-url pi-provider-env-keys
    pi-provider-builtin-models pi-provider-catalog? pi-provider-catalog-kinds
    pi-provider-quota-error-handler pi-provider-quota-error pi-provider-oauth
    pi-provider-auth-methods
  ) ;export
  (begin

    (define PI_PROVIDERS
      (list (cons "all-in-one" PI_ALL_IN_ONE_PROVIDER)
        (cons "anthropic" PI_ANTHROPIC_PROVIDER)
        (cons "deepseek" (cons '(catalog-kinds api-key) PI_DEEPSEEK_PROVIDER))
        (cons "gfcode-go-cn" '((auth-methods browser-oauth)
                               (catalog-kinds oauth)))
        (cons "google" PI_GOOGLE_PROVIDER)
        (cons "kimi-coding"
          (cons '(catalog-kinds oauth api-key) PI_KIMI_CODING_PROVIDER)
        ) ;cons
        (cons "minimax-cn" (cons '(catalog-kinds api-key) PI_MINIMAX_CN_PROVIDER))
        (cons "zai-coding-cn" PI_ZAI_CODING_CN_PROVIDER)
        (cons "zai" PI_ZAI_CODING_CN_PROVIDER)
        (cons "ollama" PI_OLLAMA_PROVIDER)
        (cons "opencode" PI_OPENCODE_PROVIDER)
        (cons "opencode-go" PI_OPENCODE_PROVIDER)
        (cons "qwen-token-plan-cn"
          (cons '(catalog-kinds api-key) PI_QWEN_TOKEN_PLAN_CN_PROVIDER)
        ) ;cons
      ) ;list
    ) ;define

    (define PI_SUPPORTED_PROVIDERS
      '("google" "anthropic" "kimi-coding" "deepseek" "minimax-cn"
        "zai-coding-cn" "ollama" "opencode" "qwen-token-plan-cn" "gfcode-go-cn")
    ) ;define

    (define (pi-provider-catalog-kinds provider)
      (alist-ref/default (or (pi-provider-record provider) '()) 'catalog-kinds '())
    ) ;define
    (define (pi-provider-catalog? provider)
      (pair? (pi-provider-catalog-kinds provider))
    ) ;define

    (define PI_PROVIDER_BUILTIN_MODELS
      (list (cons "all-in-one" PI_ALL_IN_ONE_BUILTIN_MODELS)
        (cons "anthropic" PI_ANTHROPIC_BUILTIN_MODELS)
        (cons "google" PI_GOOGLE_BUILTIN_MODELS)
        (cons "zai-coding-cn" PI_ZAI_CODING_CN_BUILTIN_MODELS)
        (cons "ollama" PI_OLLAMA_BUILTIN_MODELS)
        (cons "opencode" PI_OPENCODE_BUILTIN_MODELS)
      ) ;list
    ) ;define

    (define (%p-str provider)
      (if (symbol? provider) (symbol->string provider) provider)
    ) ;define

    (define (pi-provider-record provider)
      (alist-ref/default PI_PROVIDERS (%p-str provider) #f equal?)
    ) ;define

    (define (pi-provider-api provider)
      (alist-ref/default (or (pi-provider-record provider) '())
        'api
        "google-generative-ai"
      ) ;alist-ref/default
    ) ;define

    (define (pi-provider-base-url provider)
      (alist-ref/default (or (pi-provider-record provider) '()) 'baseUrl #f)
    ) ;define

    (define (pi-provider-env-keys provider)
      (alist-ref/default (or (pi-provider-record provider) '()) 'envKeys '())
    ) ;define

    (define (pi-provider-auth-methods provider)
      (let ((record (pi-provider-record provider)))
        (cond ((not record) '())
              ((assoc 'auth-methods record) => cdr)
              ((pi-provider-oauth provider) '(api-key device-code))
              (else '(api-key))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-provider-oauth provider)
      (alist-ref/default (or (pi-provider-record provider) '()) 'oauth #f)
    ) ;define

    (define PI_PROVIDER_QUOTA_ERROR_HANDLERS
      (list (cons "zai-coding-cn" PI_ZAI_CODING_CN_QUOTA_ERROR)
        (cons "zai" PI_ZAI_CODING_CN_QUOTA_ERROR)
        (cons "kimi-coding" PI_KIMI_CODING_QUOTA_ERROR)
        (cons "minimax-cn" PI_MINIMAX_CN_QUOTA_ERROR)
        (cons "google" PI_GOOGLE_QUOTA_ERROR)
        (cons "opencode" PI_OPENCODE_QUOTA_ERROR)
        (cons "opencode-go" PI_OPENCODE_QUOTA_ERROR)
      ) ;list
    ) ;define

    (define (pi-provider-quota-error-handler provider)
      (let* ((key
               (cond ((string? provider) (string-downcase (string-trim-both provider)))
                     ((symbol? provider) (string-downcase (symbol->string provider)))
                     (else #f)
               ) ;cond
             ) ;key
             (pair (and key (assoc key PI_PROVIDER_QUOTA_ERROR_HANDLERS)))
            ) ;
        (and pair (cdr pair))
      ) ;let*
    ) ;define

    (define* (pi-provider-quota-error status-code body-str (provider #f))
      (let ((handler (pi-provider-quota-error-handler provider)))
        (if (procedure? handler)
          (catch #t (lambda () (handler status-code body-str)) (lambda args #f))
          #f
        ) ;if
      ) ;let
    ) ;define*

    (define (pi-provider-builtin-models provider)
      (alist-ref/default PI_PROVIDER_BUILTIN_MODELS (%p-str provider) '() equal?)
    ) ;define

  ) ;begin
) ;define-library
