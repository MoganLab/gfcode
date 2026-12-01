;; responses-build-endpoint
;; 返回 Responses 请求地址，不重复追加路径。
;;
;; 语法
;; ----
;; (responses-build-endpoint base-url)
;;
;; 参数
;; ----
;; base-url 可为服务根地址或完整端点。
;;
;; 返回值
;; ----
;; 返回 Responses 请求地址，不重复追加路径。

(import (scheme base) (liii check) (liii pi ai api openai-responses request))

(check-set-mode! 'report-failed)

(check (responses-build-endpoint "https://example.org")
  =>
  "https://example.org/v1/responses"
) ;check
(check (responses-build-endpoint "https://example.org/v1/responses")
  =>
  "https://example.org/v1/responses"
) ;check

(check-report)
