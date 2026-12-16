;; pi-resolve-model-metadata
;; 解析模型的 base URL、上下文窗口和最大输出 token 等元数据。
;;
;; 语法
;; ----
;; (pi-resolve-model-metadata provider model-id models-store)
;; (pi-resolve-model-metadata provider model-id models-store opt-env)
;;
;; 参数
;; ----
;; provider : string? 或 symbol?
;; 模型供应商名称。
;;
;; model-id : string?
;; 模型标识。
;;
;; models-store : alist?
;; 模型元数据存储目录。
;;
;; opt-env : list?
;; 可选环境变量表。
;;
;; 返回值
;; ----
;; pi-model-metadata?
;; 包含模型名称、provider、base-url、context-window 和 max-tokens 的 record。

(import (liii check)
  (liii pi ai config model-metadata)
  (liii pi ai models meta)
) ;import

(check-set-mode! 'report-failed)

(let ((m (pi-resolve-model-metadata "kimi-coding" "unlisted" '())))
  (check (pi-model-metadata? m) => #t)
  (check (pi-model-metadata-id m) => "unlisted")
  (check (pi-model-metadata-provider m) => "kimi-coding")
  (check (pi-model-metadata-base-url m) => "https://api.kimi.com/coding/v1")
  (check (pi-model-metadata-context-window m) => 262144)
  (check (pi-model-metadata-matched? m) => #f)
) ;let

(let ((m (pi-resolve-model-metadata "opencode" "unlisted" '())))
  (check (pi-model-metadata? m) => #t)
  (check (pi-model-metadata-id m) => "unlisted")
  (check (pi-model-metadata-provider m) => "opencode")
  (check (pi-model-metadata-base-url m) => "https://opencode.ai/zen/go/v1")
  (check (pi-model-metadata-context-window m) => 1000000)
  (check (pi-model-metadata-matched? m) => #f)
) ;let

;; anthropic：空目录时回退内置模型目录
(let ((m (pi-resolve-model-metadata "anthropic" "claude-opus-5-5" '())))
  (check (pi-model-metadata-name m) => "Claude Opus 5.5")
  (check (pi-model-metadata-base-url m) => "https://api.anthropic.com")
  (check (pi-model-metadata-context-window m) => 1000000)
  (check (pi-model-metadata-max-tokens m) => 128000)
  (check (pi-model-metadata-matched? m) => #t)
) ;let

;; anthropic：未知模型用 provider 默认值
(let ((m (pi-resolve-model-metadata "anthropic" "unlisted" '())))
  (check (pi-model-metadata-base-url m) => "https://api.anthropic.com")
  (check (pi-model-metadata-context-window m) => 1000000)
  (check (pi-model-metadata-max-tokens m) => 64000)
  (check (pi-model-metadata-matched? m) => #f)
) ;let

;; qwen-token-plan-cn：空目录时保留供应商参数，但不匹配内置模型
;; （回归：all-in-one 链节点不在用户 catalog 时，压缩窗口判定
;;  不能拿到 Google 端点 + 128K 的错误兜底）
(let ((m (pi-resolve-model-metadata "qwen-token-plan-cn" "qwen3.8-max" '())))
  (check (pi-model-metadata-name m) => "qwen3.8-max")
  (check (pi-model-metadata-base-url m)
    =>
    "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1"
  ) ;check
  (check (pi-model-metadata-context-window m) => 1000000)
  (check (pi-model-metadata-max-tokens m) => 131072)
  (check (pi-model-metadata-matched? m) => #f)
) ;let

;; qwen-token-plan-cn：其他供应商的目录不提供 qwen 模型
(let ((m
        (pi-resolve-model-metadata "qwen-token-plan-cn"
          "qwen3.8-max"
          '(("google" ("models" (("id" . "gemini-3.8-flash")))))
        ) ;pi-resolve-model-metadata
      ) ;m
     ) ;
  (check (pi-model-metadata-base-url m)
    =>
    "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1"
  ) ;check
  (check (pi-model-metadata-context-window m) => 1000000)
  (check (pi-model-metadata-matched? m) => #f)
) ;let

;; qwen-token-plan-cn：未知模型用 provider 默认值（非 Google 兜底）
(let ((m (pi-resolve-model-metadata "qwen-token-plan-cn" "unlisted" '())))
  (check (pi-model-metadata-base-url m)
    =>
    "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1"
  ) ;check
  (check (pi-model-metadata-context-window m) => 1000000)
  (check (pi-model-metadata-max-tokens m) => 131072)
  (check (pi-model-metadata-matched? m) => #f)
) ;let

;; minimax-cn：登录同步目录只有 id/display_name，规格缺失时用供应商兜底。
;; max_tokens 兜底必须等于服务端上限 262144，否则 HTTP 400 invalid params
;; ... does not support max tokens > 262144 (2013)。
(let ((m (pi-resolve-model-metadata "minimax-cn" "MiniMax-M4" '())))
  (check (pi-model-metadata-base-url m) => "https://api.minimaxi.com/anthropic")
  (check (pi-model-metadata-context-window m) => 1000000)
  (check (pi-model-metadata-max-tokens m) => 262144)
  (check (pi-model-metadata-matched? m) => #f)
) ;let

;; minimax-cn：已同步但只有身份字段的模型文件同样落到兜底规格
(let* ((store
         '(("minimax-cn"
            ("models" (("id" . "MiniMax-M4") ("name" . "MiniMax-M4")))))
       ) ;store
       (m (pi-resolve-model-metadata "minimax-cn" "MiniMax-M4" store))
      ) ;
  (check (pi-model-metadata-max-tokens m) => 262144)
  (check (pi-model-metadata-context-window m) => 1000000)
  (check (pi-model-metadata-matched? m) => #t)
) ;let*

;; minimax-cn：本地模型文件显式规格优先于供应商兜底
(let* ((store
         '(("minimax-cn"
            ("models" (("id" . "MiniMax-M2.7") ("maxTokens" . 131072)))))
       ) ;store
       (m (pi-resolve-model-metadata "minimax-cn" "MiniMax-M2.7" store))
      ) ;
  (check (pi-model-metadata-max-tokens m) => 131072)
) ;let*

;; 两种 DeepSeek 协议共用 provider；Anthropic 专用的环境变量不能污染 Flash。
(let* ((store
         '(("deepseek"
            ("models"
             (("id" . "deepseek-flash")
              ("api" . "openai-completions")
              ("baseUrl" . "https://api.deepseek.com"))
             (("id" . "deepseek-v4-pro")
              ("baseUrl" . "https://api.deepseek.com")))))
       ) ;store
       (env '(("ANTHROPIC_BASE_URL" . "https://api.deepseek.com/anthropic")))
      ) ;
  (check (pi-model-metadata-base-url (pi-resolve-model-metadata "deepseek" "deepseek-flash" store env)
         ) ;pi-model-metadata-base-url
    =>
    "https://api.deepseek.com"
  ) ;check
  (check (pi-model-metadata-base-url (pi-resolve-model-metadata "deepseek" "deepseek-v4-pro" store '())
         ) ;pi-model-metadata-base-url
    =>
    "https://api.deepseek.com/anthropic"
  ) ;check
) ;let*

(check-report)
