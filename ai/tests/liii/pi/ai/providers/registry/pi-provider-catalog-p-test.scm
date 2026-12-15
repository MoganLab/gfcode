;; pi-provider-catalog?
;; 判断供应商是否使用登录同步的模型目录。
;; 语法
;; ----
;; (pi-provider-catalog? provider)
;; 参数
;; ----
;; provider : string 或 symbol，供应商标识。
;; 返回值
;; ----
;; 支持同步目录为 #t，其他及未知供应商为 #f，不读取凭据。
(import (liii check) (liii pi ai providers registry))
(check-set-mode! 'report-failed)
(for-each
  (lambda (p)
    (check-true (pi-provider-catalog? p))
    (check-true (pi-provider-catalog? (string->symbol p)))
    (check-true (pair? (pi-provider-record p)))
    (check-false (assoc p PI_PROVIDER_BUILTIN_MODELS))
  ) ;lambda
  '("gfcode-go-cn" "kimi-coding" "deepseek" "qwen-token-plan-cn" "minimax-cn")
) ;for-each
(check-false (pi-provider-catalog? "google"))
(check-false (pi-provider-catalog? "custom"))

(check-report)
