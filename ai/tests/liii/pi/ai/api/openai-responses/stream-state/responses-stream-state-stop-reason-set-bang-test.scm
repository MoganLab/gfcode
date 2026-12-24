;; responses-stream-state-stop-reason-set!
;; 设置 OpenAI Responses 流状态中的字段：Responses 状态映射后的停止原因。
;;
;; 语法
;; ----
;; (responses-stream-state-stop-reason-set! state value)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;; value : string | #f
;; Responses 状态映射后的停止原因。
;;
;; 返回值
;; ----
;; 未指定
;; 通过副作用更新流状态。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (responses-stream-state-stop-reason-set! state "length")
  (check (responses-stream-state-stop-reason state) => "length")
  (responses-stream-state-stop-reason-set! state "toolUse")
  (check (responses-stream-state-stop-reason state) => "toolUse")
) ;let

(check-report)
