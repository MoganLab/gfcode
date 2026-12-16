;; PI_MINIMAX_CN_BUILTIN_MODELS
;; MiniMax 国内版本地维护的模型元数据参考清单。
;; minimax-cn 已接入登录同步模型目录，不再登记进 PI_PROVIDER_BUILTIN_MODELS；
;; 本常量保留作为模型文件（models/minimax-cn/*.json）规格字段的参考基准。
;;
;; 语法
;; ----
;; PI_MINIMAX_CN_BUILTIN_MODELS
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; list?
;; 包含各内置模型配置信息的关联列表。

(import (liii check) (liii pi ai providers minimax-cn))

(check-set-mode! 'report-failed)

(import (only (liii pi ai providers registry) pi-provider-builtin-models))

(check-true (pair? PI_MINIMAX_CN_BUILTIN_MODELS))
(check (length PI_MINIMAX_CN_BUILTIN_MODELS) => 5)

;; 同步目录供应商：注册表不再提供内置目录
(check (pi-provider-builtin-models "minimax-cn") => '())

(let ((m4 (car PI_MINIMAX_CN_BUILTIN_MODELS)))
  (check (cdr (assoc "id" m4)) => "MiniMax-M4")
  (check (cdr (assoc "name" m4)) => "MiniMax M4")
  (check (cdr (assoc "baseUrl" m4)) => "https://api.minimax.cn/anthropic")
  (check (cdr (assoc "input" m4)) => '("text" "image"))
  (check (cdr (assoc "reasoning" m4)) => #t)
  (check (cdr (assoc "contextWindow" m4)) => 1000000)
  (check (cdr (assoc "maxTokens" m4)) => 262144)
) ;let

;; MiniMax 服务端对全系模型的 max_tokens 上限为 262144，参考清单不得超过
(for-each
  (lambda (m) (check (<= (cdr (assoc "maxTokens" m)) 262144) => #t))
  PI_MINIMAX_CN_BUILTIN_MODELS
) ;for-each

(check-report)
