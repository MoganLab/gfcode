;; PI_PROVIDER_BUILTIN_MODELS
;; 各 provider 的内置模型定义列表。
;; 语法
;; ----
;; PI_PROVIDER_BUILTIN_MODELS
;; 参数
;; ----
;; 无
;; 返回值
;; ----
;; 仅包含静态目录的供应商名称及模型定义的关联列表。
(import (liii check) (liii pi ai providers registry))
(check-set-mode! 'report-failed)
(check (map car PI_PROVIDER_BUILTIN_MODELS)
  =>
  '("all-in-one" "anthropic" "google" "minimax-cn" "zai-coding-cn" "ollama"
    "opencode")
) ;check
(check
  (map (lambda (entry) (length (cdr entry))) PI_PROVIDER_BUILTIN_MODELS)
  =>
  '(2 4 24 5 10 3 27)
) ;check

(define (check-models p ids)
  (let ((actual
          (map (lambda (m) (cdr (assoc "id" m))) (pi-provider-builtin-models p))
        ) ;actual
       ) ;
    (for-each
      (lambda (id) (check-true (pair? (member id actual))))
      ids
    ) ;for-each
  ) ;let
) ;define
(check-models "all-in-one" '("fast" "best"))
(check-models "anthropic" '("claude-opus-5-5"))
(check-models "google" '("gemini-3.8-flash" "gemini-4-hydrogen"))
(check-models "minimax-cn" '("MiniMax-M4" "MiniMax-M3.1-Flash" "MiniMax-M3"))
(check-models "ollama" '("qwen2.5-coder:latest"))
(check-models "zai-coding-cn" '("glm-5.3"))
(check-models "opencode" '("deepseek-v4.1-flash"))

(check-report)
