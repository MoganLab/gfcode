;; responses-stream-state-blocks
;; 读取 OpenAI Responses 流状态中的字段：已完成的消息块列表。
;;
;; 语法
;; ----
;; (responses-stream-state-blocks state)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;;
;; 返回值
;; ----
;; list
;; 已完成的消息块列表。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (check (responses-stream-state? state) => #t)
  (check (responses-stream-state-blocks state) => '())
) ;let

(let ((state (make-responses-stream-state :blocks '(blk-a))))
  (check (responses-stream-state-blocks state) => '(blk-a))
) ;let

(check-report)
