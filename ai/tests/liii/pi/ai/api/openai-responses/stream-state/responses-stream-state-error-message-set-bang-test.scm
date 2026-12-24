;; responses-stream-state-error-message-set!
;; 设置 OpenAI Responses 流状态中的字段：错误描述信息；无错误时为 #f。
;;
;; 语法
;; ----
;; (responses-stream-state-error-message-set! state value)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;; value : string | #f
;; 错误描述信息；无错误时为 #f。
;;
;; 返回值
;; ----
;; 未指定
;; 通过副作用更新流状态。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (responses-stream-state-error-message-set! state "err-a")
  (check (responses-stream-state-error-message state) => "err-a")
  (responses-stream-state-error-message-set! state "err-b")
  (check (responses-stream-state-error-message state) => "err-b")
) ;let

(check-report)
