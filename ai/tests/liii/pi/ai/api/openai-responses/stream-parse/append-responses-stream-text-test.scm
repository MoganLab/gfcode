;; append-responses-stream-text
;; 无回调时也要保留正文。
;;
;; 语法
;; ----
;; (append-responses-stream-text state text on-event)
;;
;; 参数
;; ----
;; state 为流状态，text 为正文增量，on-event 为回调或 #f。
;;
;; 返回值
;; ----
;; 未指定；忽略空字符串，非空增量合并为正文块。

(import (liii check)
  (liii pi ai api openai-responses stream-state)
  (liii pi ai api openai-responses stream-parse)
) ;import
(check-set-mode! 'report-failed)
(let ((state (make-responses-stream-state)))
  (append-responses-stream-text state "" #f)
  (check (responses-stream-state-blocks state) => '())
  (append-responses-stream-text state "a" #f)
  (append-responses-stream-text state "b" #f)
  (check (responses-stream-state-last-text state) => "ab")
  (check (length (responses-stream-state-blocks state)) => 1)
) ;let

(check-report)
