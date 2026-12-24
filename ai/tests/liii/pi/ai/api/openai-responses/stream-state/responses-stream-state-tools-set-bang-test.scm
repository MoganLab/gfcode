;; responses-stream-state-tools-set!
;; 设置 OpenAI Responses 流状态中的字段：正在拼接的工具调用关联表。
;;
;; 语法
;; ----
;; (responses-stream-state-tools-set! state value)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;; value : list
;; 正在拼接的工具调用关联表。
;;
;; 返回值
;; ----
;; 未指定
;; 通过副作用更新流状态。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (responses-stream-state-tools-set! state '(tc-a))
  (check (responses-stream-state-tools state) => '(tc-a))
  (responses-stream-state-tools-set! state '(tc-b))
  (check (responses-stream-state-tools state) => '(tc-b))
) ;let

(check-report)
