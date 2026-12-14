;; extract-responses-stream-error-message
;; 提取 JSON 错误说明。
;;
;; 语法
;; ----
;; (extract-responses-stream-error-message body)
;;
;; 参数
;; ----
;; body 为响应体字符串。
;;
;; 返回值
;; ----
;; 返回错误说明；无效 JSON 返回 #f。

(import (liii check) (liii pi ai api openai-responses stream-parse))
(check-set-mode! 'report-failed)
(check (extract-responses-stream-error-message "{\"error\":{\"message\":\"boom\"}}")
  =>
  "boom"
) ;check
(check (extract-responses-stream-error-message "{\"error\":\"oops\"}")
  =>
  "oops"
) ;check
(check (extract-responses-stream-error-message "not json") => #f)

(check-report)
