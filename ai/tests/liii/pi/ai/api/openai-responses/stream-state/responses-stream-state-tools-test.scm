;; responses-stream-state-tools
;; 读取 OpenAI Responses 流状态中的字段：正在拼接的工具调用关联表。
;;
;; 语法
;; ----
;; (responses-stream-state-tools state)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;;
;; 返回值
;; ----
;; list
;; 正在拼接的工具调用关联表。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (check (responses-stream-state? state) => #t)
  (check (responses-stream-state-tools state) => '())
) ;let

(let ((state (make-responses-stream-state :tools '(tc-a))))
  (check (responses-stream-state-tools state) => '(tc-a))
) ;let

(check-report)
