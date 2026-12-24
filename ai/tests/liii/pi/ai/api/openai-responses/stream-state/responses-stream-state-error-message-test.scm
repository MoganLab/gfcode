;; responses-stream-state-error-message
;; 读取 OpenAI Responses 流状态中的字段：错误描述信息；无错误时为 #f。
;;
;; 语法
;; ----
;; (responses-stream-state-error-message state)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;;
;; 返回值
;; ----
;; string | #f
;; 错误描述信息；无错误时为 #f。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (check (responses-stream-state? state) => #t)
  (check (responses-stream-state-error-message state) => #f)
) ;let

(let ((state (make-responses-stream-state :error-message "err-a")))
  (check (responses-stream-state-error-message state) => "err-a")
) ;let

(check-report)
