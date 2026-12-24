;; responses-stream-state-blocks-set!
;; 设置 OpenAI Responses 流状态中的字段：已完成的消息块列表。
;;
;; 语法
;; ----
;; (responses-stream-state-blocks-set! state value)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;; value : list
;; 已完成的消息块列表。
;;
;; 返回值
;; ----
;; 未指定
;; 通过副作用更新流状态。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (responses-stream-state-blocks-set! state '(blk-a))
  (check (responses-stream-state-blocks state) => '(blk-a))
  (responses-stream-state-blocks-set! state '(blk-b))
  (check (responses-stream-state-blocks state) => '(blk-b))
) ;let

(check-report)
