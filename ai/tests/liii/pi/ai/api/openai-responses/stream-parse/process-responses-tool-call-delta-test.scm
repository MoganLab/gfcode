;; process-responses-tool-call-delta
;; 在没有回调时按输出索引累积工具参数。
;;
;; 语法
;; ----
;; (process-responses-tool-call-delta ev state on-event)
;;
;; 参数
;; ----
;; ev 为参数增量对象，state 为流状态，on-event 为回调或 #f。
;;
;; 返回值
;; ----
;; 未指定；未收尾前仅缓存，不提交工具块。

(import (liii check)
  (liii json)
  (liii pi ai api openai-responses stream-state)
  (liii pi ai api openai-responses stream-parse)
) ;import
(check-set-mode! 'report-failed)
(let ((state (make-responses-stream-state)))
  (process-responses-tool-call-delta (string->json "{\"output_index\":1,\"delta\":\"{\"}")
    state
    #f
  ) ;process-responses-tool-call-delta
  (process-responses-tool-call-delta (string->json "{\"output_index\":1,\"delta\":\"}\"}")
    state
    #f
  ) ;process-responses-tool-call-delta
  (check (map car (responses-stream-state-tools state)) => '(1))
  (check (responses-stream-state-blocks state) => '())
) ;let

(check-report)
