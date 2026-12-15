;; finish-responses-stream
;; 流失败时不提交待处理工具。
;;
;; 语法
;; ----
;; (finish-responses-stream state on-event)
;;
;; 参数
;; ----
;; state 为流状态，on-event 接收增量事件或为 #f。
;;
;; 返回值
;; ----
;; 未指定；失败时保持 error，丢弃工具且不发出 toolcall_end。

(import (liii check)
  (liii json)
  (liii pi ai message)
  (liii pi ai api openai-responses stream-state)
  (liii pi ai api openai-responses stream-parse)
) ;import
(check-set-mode! 'report-failed)

(define (failed-tool tool-frame failure)
  (let* ((state (make-responses-stream-state))
         (events '())
         (emit
           (lambda (ev) (set! events (cons (cdr (assoc 'type ev)) events)))
         ) ;emit
        ) ;
    (process-responses-chunk (string->json tool-frame) state emit)
    (process-responses-chunk (string->json failure) state emit)
    (finish-responses-stream state emit)
    (check (responses-stream-state-stop-reason state) => "error")
    (check (responses-stream-state-blocks state) => '())
    (check (responses-stream-state-tools state) => '())
    (check (member "toolcall_end" events) => #f)
  ) ;let*
) ;define
(failed-tool "{\"type\":\"response.function_call_arguments.delta\",\"delta\":\"{\"}"
  "{\"type\":\"response.failed\"}"
) ;failed-tool
(failed-tool "{\"type\":\"response.output_item.done\",\"item\":{\"type\":\"function_call\",\"name\":\"bash\",\"arguments\":\"{}\"}}"
  "{\"type\":\"error\",\"message\":\"failed\"}"
) ;failed-tool

;; 正常结束但未收到参数增量时，不能把 EOF 写入消息。
(let ((state (make-responses-stream-state)))
  (process-responses-chunk '(("type" . "response.output_item.added")
                             ("item"
                              ("type" . "function_call")
                              ("id" . "a")
                              ("name" . "edit")))
    state
    #f
  ) ;process-responses-chunk
  (finish-responses-stream state #f)
  (let ((block (car (responses-stream-state-blocks state))))
    (check (pi-tool-call-block-id block) => "a")
    (check (pi-tool-call-block-arguments block) => '(()))
  ) ;let
) ;let

(check-report)
