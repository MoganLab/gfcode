;; pi-provider-default-model
;; 返回指定 provider 的默认模型标识。
;;
;; 语法
;; ----
;; (pi-provider-default-model provider)
;;
;; 参数
;; ----
;; provider : string | symbol
;; 供应商名称。
;;
;; 返回值
;; ----
;; string 或 #f
;; 同步目录的供应商没有固定默认模型，返回 #f；未知 provider 回退到通用默认模型。

(import (liii check) (liii pi ai models defaults))

(check-set-mode! 'report-failed)

;; pi-provider-default-model
;; 返回指定 provider 的默认模型标识

(check (pi-provider-default-model "google") => "gemini-3.8-flash")
(check (pi-provider-default-model "anthropic") => "claude-opus-5-5")
(check-false (pi-provider-default-model "kimi-coding"))
(check-false (pi-provider-default-model "gfcode-go-cn"))
(check (pi-provider-default-model "glm") => "glm-5.3")
(check-false (pi-provider-default-model "deepseek"))
(check (pi-provider-default-model "minimax") => "MiniMax-M3.1-Flash")
(check (pi-provider-default-model "minimax-cn") => "MiniMax-M3.1-Flash")
(check (pi-provider-default-model "zai-coding-cn") => "glm-5.3")
(check (pi-provider-default-model "opencode") => "deepseek-v4.1-flash")
(check (pi-provider-default-model "opencode-go") => "deepseek-v4.1-flash")
(check-false (pi-provider-default-model "qwen-token-plan-cn"))
(check (pi-provider-default-model "other") => "gemini-3.8-flash")

(check-report)
