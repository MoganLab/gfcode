;; responses-stream-state-stop-reason
;; 读取 OpenAI Responses 流状态中的字段：Responses 状态映射后的停止原因。
;;
;; 语法
;; ----
;; (responses-stream-state-stop-reason state)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;;
;; 返回值
;; ----
;; string | #f
;; Responses 状态映射后的停止原因。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (check (responses-stream-state? state) => #t)
  (check (responses-stream-state-stop-reason state) => "stop")
) ;let

(let ((state (make-responses-stream-state :stop-reason "length")))
  (check (responses-stream-state-stop-reason state) => "length")
) ;let

(check-report)
