;; process-responses-chunk
;; 解析 Responses 事件并更新流状态。
;;
;; 语法
;; ----
;; (process-responses-chunk json-obj stream-state on-event [on-failure])
;;
;; 参数
;; ----
;; json-obj 为事件对象，stream-state 为流状态，on-event 为回调或 #f。
;; 可选 on-failure 接收事件名、错误码、错误类型、响应 ID 和是否有待处理工具。
;;
;; 返回值
;; ----
;; 返回值未指定。失败时保留正文及用量，记录 error 状态和错误详情。

(import (liii check)
  (liii json)
  (liii string)
  (liii pi ai api openai-responses)
  (liii pi ai api openai-responses stream-state)
  (liii pi ai api openai-responses stream-parse)
  (liii pi ai message)
) ;import

(check-set-mode! 'report-failed)

(define (make-state)
  (make-responses-stream-state '() #f '() "stop" #f '())
) ;define

;; 文本增量 -> text block 与 text_start/text_delta 事件
(let* ((state (make-state))
       (events '())
       (emit (lambda (ev) (set! events (cons ev events))))
       (chunk (string->json "{\"type\":\"response.output_text.delta\",\"delta\":\"Hel\",\"output_index\":0}"
              ) ;string->json
       ) ;chunk
      ) ;
  (process-responses-chunk chunk state emit)
  (process-responses-chunk (string->json "{\"type\":\"response.output_text.delta\",\"delta\":\"lo\"}")
    state
    emit
  ) ;process-responses-chunk
  (let ((blocks (responses-stream-state-blocks state)))
    (check (length blocks) => 1)
    (check (pi-text-block? (car blocks)) => #t)
    (check (pi-text-block-text (car blocks)) => "Hello")
  ) ;let
  (check (responses-stream-state-last-text state) => "Hello")
  ;; 事件顺序：text_start 在最早，最后是 text_delta
  (let ((types (map (lambda (e) (cdr (assoc 'type e))) (reverse events))))
    (check (car types) => "text_start")
    (check (list-ref types (- (length types) 1)) => "text_delta")
  ) ;let
) ;let*

;; 推理文本增量 -> thinking block 与 thinking 事件
(let* ((state (make-state))
       (events '())
       (emit (lambda (ev) (set! events (cons ev events))))
      ) ;
  (process-responses-chunk (string->json "{\"type\":\"response.reasoning_text.delta\",\"delta\":\"thinking...\"}"
                           ) ;string->json
    state
    emit
  ) ;process-responses-chunk
  (let ((blocks (responses-stream-state-blocks state)))
    (check (length blocks) => 1)
    (check (pi-thinking-block? (car blocks)) => #t)
    (check (pi-thinking-block-thinking (car blocks)) => "thinking...")
  ) ;let
) ;let*

;; 工具调用增量 -> function_call block 与 toolcall_* 事件
(let* ((state (make-state))
       (events '())
       (emit (lambda (ev) (set! events (cons ev events))))
      ) ;
  ;; output_item.added 带 name
  (process-responses-chunk (string->json "{\"type\":\"response.output_item.added\",\"output_index\":0,\"item\":{\"type\":\"function_call\",\"id\":\"fc_1\",\"name\":\"bash\"}}"
                           ) ;string->json
    state
    emit
  ) ;process-responses-chunk
  ;; 参数增量
  (process-responses-chunk (string->json "{\"type\":\"response.function_call_arguments.delta\",\"output_index\":0,\"item_id\":\"fc_1\",\"delta\":\"{\\\"command\\\":\\\"ls\\\"}\"}"
                           ) ;string->json
    state
    emit
  ) ;process-responses-chunk
  (finish-responses-stream state emit)
  (let ((blocks (responses-stream-state-blocks state)))
    (check (length blocks) => 1)
    (check (pi-tool-call-block? (car blocks)) => #t)
    (check (pi-tool-call-block-name (car blocks)) => "bash")
    (check
      (cdr (assoc "command" (pi-tool-call-block-arguments (car blocks))))
      =>
      "ls"
    ) ;check
  ) ;let
  (check (responses-stream-state-stop-reason state) => "toolUse")
  (let ((types (map (lambda (e) (cdr (assoc 'type e))) (reverse events))))
    (check-true (if (member "toolcall_start" types) #t #f))
    (check-true (if (member "toolcall_end" types) #t #f))
  ) ;let
) ;let*

;; response.completed 事件携带 usage 与 stop-reason
(let* ((state (make-state)) (emit (lambda (ev) #t)))
  (process-responses-chunk (string->json "{\"type\":\"response.completed\",\"response\":{\"status\":\"completed\",\"usage\":{\"input_tokens\":12,\"output_tokens\":5,\"input_tokens_details\":{\"cached_tokens\":8}}}}"
                           ) ;string->json
    state
    emit
  ) ;process-responses-chunk
  (check (responses-stream-state-stop-reason state) => "stop")
  (let ((usage (responses-stream-state-usage state)))
    (check (cdr (assoc 'input usage)) => 4)
    (check (cdr (assoc 'cacheRead usage)) => 8)
    (check (cdr (assoc 'totalTokens usage)) => 17)
  ) ;let
) ;let*

;; 截断时终态 usage 覆盖中间快照，不能重复累加。
(let ((state (make-state)))
  (process-responses-chunk (string->json "{\"type\":\"response.created\",\"usage\":{\"input_tokens\":10}}")
    state
    #f
  ) ;process-responses-chunk
  (process-responses-chunk (string->json "{\"type\":\"response.incomplete\",\"response\":{\"usage\":{\"input_tokens\":100,\"output_tokens\":5,\"input_tokens_details\":{\"cached_tokens\":80,\"cache_write_tokens\":10}}}}"
                           ) ;string->json
    state
    #f
  ) ;process-responses-chunk
  (check (responses-stream-state-stop-reason state) => "length")
  (let ((usage (responses-stream-state-usage state)))
    (check (cdr (assoc 'input usage)) => 10)
    (check (cdr (assoc 'cacheRead usage)) => 80)
    (check (cdr (assoc 'cacheWrite usage)) => 10)
    (check (cdr (assoc 'totalTokens usage)) => 105)
  ) ;let
) ;let

;; 错误事件记录 error-message
(let* ((state (make-state)) (emit (lambda (ev) #t)))
  (process-responses-chunk (string->json "{\"type\":\"error\",\"error\":{\"message\":\"bad key\",\"type\":\"auth\"}}"
                           ) ;string->json
    state
    emit
  ) ;process-responses-chunk
  (check (responses-stream-state-error-message state) => "bad key")
  (check (responses-stream-state-stop-reason state) => "error")
) ;let*

(define (check-error frame expected . expected-code)
  (let ((state (make-state)) (actual-code #f))
    (process-responses-chunk (string->json frame)
      state
      #f
      (lambda (event code kind id pending-tools?) (set! actual-code code))
    ) ;process-responses-chunk
    (check (responses-stream-state-stop-reason state) => "error")
    (when (pair? expected-code)
      (check actual-code => (car expected-code))
    ) ;when
    (let ((msg (or (responses-stream-state-error-message state) "")))
      (for-each (lambda (part) (check-true (string-contains? msg part))) expected)
    ) ;let
  ) ;let
) ;define

(check-error "{\"type\":\"response.failed\",\"response\":{\"error\":{\"message\":\"nested\",\"code\":\"server_busy\"}}}"
  '("nested" "server_busy")
) ;check-error
(check-error "{\"type\":\"response.failed\",\"response\":{\"error\":{\"message\":\"input too large\",\"code\":\"context_length_exceeded\"}}}"
  '("input too large" "context_length_exceeded")
  "context_length_exceeded"
) ;check-error
(check-error "{\"type\":\"response.failed\",\"error\":{\"message\":\"top\"}}"
  '("top")
) ;check-error
(check-error "{\"type\":\"response.failed\"}" '("response.failed"))
(check-error "{\"type\":\"error\",\"message\":\"denied\",\"code\":\"auth\"}"
  '("denied" "auth")
) ;check-error
(check-error "{\"type\":\"response.failed\",\"response\":{\"error\":{\"message\":\"nested\"}},\"error\":{\"message\":\"top\",\"code\":\"mixed\"}}"
  '("nested" "mixed")
) ;check-error

(let ((state (make-state)))
  (process-responses-chunk (string->json "{\"type\":\"response.incomplete\"}")
    state
    #f
  ) ;process-responses-chunk
  (check (responses-stream-state-stop-reason state) => "length")
) ;let

;; SSE 解码器：多帧 + 终态
(let* ((state (make-state))
       (events '())
       (emit (lambda (ev) (set! events (cons ev events))))
       (decoder (make-responses-stream-decoder state emit))
       (sse (string-append "event: response.output_text.delta\n"
              "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Hi\"}\n\n"
              "event: response.completed\n"
              "data: {\"type\":\"response.completed\",\"response\":{\"status\":\"completed\"}}\n\n"
            ) ;string-append
       ) ;sse
      ) ;
  (decoder sse)
  (check (responses-stream-state-last-text state) => "Hi")
  (check (responses-stream-state-stop-reason state) => "stop")
  (check (pi-text-block-text (car (responses-stream-state-blocks state))) => "Hi")
) ;let*

(check-report)
