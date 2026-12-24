;; responses-stream-state-last-text
;; 读取 OpenAI Responses 流状态中的字段：当前正在累积的文本；没有活动文本块时为 #f。
;;
;; 语法
;; ----
;; (responses-stream-state-last-text state)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;;
;; 返回值
;; ----
;; string | #f
;; 当前正在累积的文本；没有活动文本块时为 #f。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (check (responses-stream-state? state) => #t)
  (check (responses-stream-state-last-text state) => #f)
) ;let

(let ((state (make-responses-stream-state :last-text "partial")))
  (check (responses-stream-state-last-text state) => "partial")
) ;let

(check-report)
