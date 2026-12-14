;; make-responses-stream-decoder
;; 解码 SSE，失败终态后不再处理附加帧。
;;
;; 语法
;; ----
;; (make-responses-stream-decoder state on-event [on-failure])
;;
;; 参数
;; ----
;; state 为流状态，on-event 为回调或 #f。可选 on-failure 接收事件名、错误码、错误类型、响应 ID 和是否有待处理工具。
;;
;; 返回值
;; ----
;; 接收字符串分块的过程。失败时保留正文、错误详情和用量。

(import (liii check)
  (liii string)
  (liii pi ai api openai-responses stream-state)
  (liii pi ai api openai-responses stream-parse)
) ;import
(check-set-mode! 'report-failed)

(let* ((state (make-responses-stream-state))
       (decode (make-responses-stream-decoder state #f))
       (err "{\"code\":\"middleware_failed\",\"message\":\"Response middleware returned an invalid stream.\",\"type\":\"server_error\"}"
       ) ;err
      ) ;
  (decode "data: {\"type\":\"response.output_text.delta\",\"delta\":\"partial\"}\n\nevent: response.failed\n"
  ) ;decode
  (decode (string-append "data: {\"error\":" err ",\"response\":{\"error\":" err
            ",\"usage\":{\"input_tokens\":12},\"id\":\"resp_example\",\"status\":\"failed\"},\"type\":\"response.failed\"}\n\n"
            "data: {\"payload_truncated\":true}\n\ndata: {\"type\":\"response.completed\"}\n\n"
          ) ;string-append
  ) ;decode
  (check (responses-stream-state-stop-reason state) => "error")
  (check (responses-stream-state-last-text state) => "partial")
  (check (cdr (assoc 'input (responses-stream-state-usage state))) => 12)
  (let ((msg (or (responses-stream-state-error-message state) "")))
    (for-each (lambda (part) (check-true (string-contains? msg part)))
      '("middleware_failed"
        "resp_example"
        "Response middleware returned an invalid stream.")
    ) ;for-each
  ) ;let
) ;let*

(check-report)
