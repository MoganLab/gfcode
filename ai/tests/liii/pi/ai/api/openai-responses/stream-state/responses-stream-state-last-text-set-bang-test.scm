;; responses-stream-state-last-text-set!
;; 设置 OpenAI Responses 流状态中的字段：当前正在累积的文本；没有活动文本块时为 #f。
;;
;; 语法
;; ----
;; (responses-stream-state-last-text-set! state value)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;; value : string | #f
;; 当前正在累积的文本；没有活动文本块时为 #f。
;;
;; 返回值
;; ----
;; 未指定
;; 通过副作用更新流状态。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (responses-stream-state-last-text-set! state "partial")
  (check (responses-stream-state-last-text state) => "partial")
  (responses-stream-state-last-text-set! state "next")
  (check (responses-stream-state-last-text state) => "next")
) ;let

(check-report)
