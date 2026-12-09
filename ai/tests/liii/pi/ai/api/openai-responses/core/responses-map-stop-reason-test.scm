;; responses-map-stop-reason
;; 将 Responses 状态映射到 pi agent 标准 stopReason。
;;
;; 语法
;; ----
;; (responses-map-stop-reason status)
;;
;; 参数
;; ----
;; status : Responses 状态字符串或符号。
;;
;; 返回值
;; ----
;; stopReason 字符串。

(import (liii check) (liii pi ai api openai-responses))

(check-set-mode! 'report-failed)

(check (responses-map-stop-reason "completed") => "stop")
(check (responses-map-stop-reason "incomplete") => "length")
(check (responses-map-stop-reason "cancelled") => "stop")
(check (responses-map-stop-reason "failed") => "error")
(check (responses-map-stop-reason "toolUse") => "toolUse")
(check (responses-map-stop-reason #f) => "error")

(check-report)
