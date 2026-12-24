;; responses-stream-state-last-reasoning-set!
;; 设置 OpenAI Responses 流状态中的字段：当前正在累积的思考内容；没有活动思考内容时为 #f。
;;
;; 语法
;; ----
;; (responses-stream-state-last-reasoning-set! state value)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;; value : string | #f
;; 当前正在累积的思考内容；没有活动思考内容时为 #f。
;;
;; 返回值
;; ----
;; 未指定
;; 通过副作用更新流状态。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (responses-stream-state-last-reasoning-set! state "thinking...")
  (check (responses-stream-state-last-reasoning state) => "thinking...")
  (responses-stream-state-last-reasoning-set! state "more thinking")
  (check (responses-stream-state-last-reasoning state) => "more thinking")
) ;let

(check-report)
