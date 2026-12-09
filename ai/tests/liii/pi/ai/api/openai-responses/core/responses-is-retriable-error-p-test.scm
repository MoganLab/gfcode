;; responses-is-retriable-error?
;; 判断 Responses API 失败是否属于可重试错误。
;;
;; 语法
;; ----
;; (responses-is-retriable-error? status-code response-body-str [provider])
;;
;; 参数
;; ----
;; status-code : HTTP 状态码。response-body-str : 响应正文。
;;
;; 返回值
;; ----
;; 布尔值。

(import (liii check) (liii pi ai api openai-responses))

(check-set-mode! 'report-failed)

(check (responses-is-retriable-error? 429 "") => #t)
(check (responses-is-retriable-error? 500 "") => #t)
(check (responses-is-retriable-error? 503 "") => #t)
(check (responses-is-retriable-error? 200 "") => #f)
(check (responses-is-retriable-error? 400 "") => #f)
(check (responses-is-retriable-error? 401 "") => #f)

(check-report)
