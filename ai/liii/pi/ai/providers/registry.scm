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

    ;; 全部 provider 注册表：id -> 配置（api/baseUrl/envKeys）。
    ;; "zai" 为 "zai-coding-cn" 的路由别名，共享同一配置。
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
        (cons "minimax-cn" PI_MINIMAX_CN_PROVIDER)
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

    ;; 实际可用的 provider。anthropic 为官方 API；glm 已移除（智谱由
    ;; zai-coding-cn 覆盖）；需要其它端点时用自定义 provider：models/<id>.json
    (define PI_SUPPORTED_PROVIDERS
      '("google" "anthropic" "kimi-coding" "deepseek" "minimax-cn"
        "zai-coding-cn" "ollama" "opencode" "qwen-token-plan-cn" "gfcode-go-cn")
    ) ;define

    ;; 与 code 层的同步策略对应，不依赖当前是否已有凭据或模型文件。
    (define (pi-provider-catalog-kinds provider)
      (alist-ref/default (or (pi-provider-record provider) '()) 'catalog-kinds '())
    ) ;define
    (define (pi-provider-catalog? provider)
      (pair? (pi-provider-catalog-kinds provider))
    ) ;define

    ;; 只有不从登录流程同步模型的供应商才能提供内置清单。
    (define PI_PROVIDER_BUILTIN_MODELS
      (list (cons "all-in-one" PI_ALL_IN_ONE_BUILTIN_MODELS)
        (cons "anthropic" PI_ANTHROPIC_BUILTIN_MODELS)
        (cons "google" PI_GOOGLE_BUILTIN_MODELS)
        (cons "minimax-cn" PI_MINIMAX_CN_BUILTIN_MODELS)
        (cons "zai-coding-cn" PI_ZAI_CODING_CN_BUILTIN_MODELS)
        (cons "ollama" PI_OLLAMA_BUILTIN_MODELS)
        (cons "opencode" PI_OPENCODE_BUILTIN_MODELS)
      ) ;list
    ) ;define

    (define (%p-str provider)
      (if (symbol? provider) (symbol->string provider) provider)
    ) ;define

    ;; 按 id 查 provider 配置，未注册返回 #f
    (define (pi-provider-record provider)
      (alist-ref/default PI_PROVIDERS (%p-str provider) #f equal?)
    ) ;define

    ;; provider 使用的协议实现标识：anthropic-messages / google-generative-ai /
    ;; openai-completions；未注册 provider 默认走 google-generative-ai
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

    ;; provider 登记的订阅 OAuth 登录方式标识（如 "kimi-code"）；
    ;; 未登记返回 #f，/login 选择器据此展示二级选择
    (define (pi-provider-oauth provider)
      (alist-ref/default (or (pi-provider-record provider) '()) 'oauth #f)
    ) ;define

    ;; 各 provider 注册的「额度耗尽」识别函数（解析错误码与响应 JSON）
    ;; 函数签名：(handler status-code body-str) -> 结果 alist 或 #f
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

    ;; 取某个 provider 注册的额度耗尽识别函数；未注册返回 #f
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

    ;; 调用某个 provider 的额度耗尽识别函数；未注册或出错时返回 #f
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
