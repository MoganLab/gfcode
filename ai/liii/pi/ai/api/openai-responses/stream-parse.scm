;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; OpenAI Responses SSE 事件映射为内部 blocks 和增量事件。
(define-library (liii pi ai api openai-responses stream-parse)
  (import (scheme base)
    (liii base)
    (liii string)
    (liii json)
    (liii sse)
    (liii pi ai message)
    (liii pi ai api openai-tool-arguments)
    (liii pi ai api openai-responses core)
    (liii pi ai api openai-responses stream-state)
  ) ;import
  (export append-responses-stream-text process-responses-tool-call-delta
    finish-responses-stream process-responses-chunk
    make-responses-stream-decoder extract-responses-stream-error-message
    %responses-event-data-key
  ) ;export
  (begin
    (define %responses-event-data-key "data")

    (define*-record-type <responses-tool-state>
      (%make-responses-tool-state (id "") (name "") (args "") (emitted #f))
      %responses-tool-state?
      (id %responses-tool-state-id)
      (name %responses-tool-state-name)
      (args %responses-tool-state-args)
      (emitted %responses-tool-state-emitted)
    ) ;define*-record-type

    (define (%parse-json data)
      (catch #t (lambda () (string->json data)) (lambda args #f))
    ) ;define

    (define (%field obj key)
      (and (json-object? obj) (json-ref obj key))
    ) ;define

    (define (%nonempty value)
      (and (string? value) (not (string-null? (string-trim-both value))) value)
    ) ;define

    (define (%text obj key)
      (%nonempty (%field obj key))
    ) ;define

    (define (%description err)
      (or (%text err "message") (%nonempty err))
    ) ;define

    (define (extract-responses-stream-error-message body)
      (%description (%field (%parse-json body) "error"))
    ) ;define

    ;; 失败详情写入现有 errorMessage；重试和日志单独使用结构化字段，
    ;; 不能从自由文本猜测错误码。收尾前记下是否有尚未提交的工具。
    (define (%fail! obj state on-failure)
      (let* ((event (%text obj "type"))
             (response (%field obj "response"))
             (nested (%field response "error"))
             (top (%field obj "error"))
             (code (or (%text nested "code") (%text top "code") (%text obj "code")))
             (kind (or (%text nested "type") (%text top "type")))
             (id (or (%text response "id") (%text obj "response_id")))
             (msg (or (%description nested) (%description top) (%text obj "message") event))
            ) ;
        (responses-stream-state-stop-reason-set! state "error")
        (responses-stream-state-error-message-set! state
          (string-append (if code (string-append "[" code "] ") "")
            msg
            (if id (string-append " (Response ID: " id ")") "")
          ) ;string-append
        ) ;responses-stream-state-error-message-set!
        (when (procedure? on-failure)
          (on-failure event code kind id (pair? (responses-stream-state-tools state)))
        ) ;when
      ) ;let*
    ) ;define

    (define (%emit state on-event type idx . fields)
      (when (procedure? on-event)
        (on-event
          (append (list (cons 'type type) (cons 'contentIndex idx))
            fields
            (list (cons 'usage (responses-stream-state-usage state)))
          ) ;append
        ) ;on-event
      ) ;when
    ) ;define

    (define (%thinking-block-index blocks)
      (let loop
        ((i 0) (rest blocks))
        (cond ((null? rest) #f)
              ((pi-thinking-block? (car rest)) i)
              (else (loop (+ i 1) (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%replace-list-index lst idx val)
      (let loop
        ((i 0) (rest lst) (acc '()))
        (cond ((null? rest) (reverse acc))
              ((= i idx) (append (reverse acc) (list val) (cdr rest)))
              (else (loop (+ i 1) (cdr rest) (cons (car rest) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (append-responses-stream-reasoning state reasoning on-event)
      (when (and (string? reasoning) (not (string-null? reasoning)))
        (let* ((blocks (responses-stream-state-blocks state))
               (idx (%thinking-block-index blocks))
               (prev (or (responses-stream-state-last-reasoning state) ""))
               (text (string-append prev reasoning))
               (signature (if idx
                            (pi-thinking-block-thinking-signature (list-ref blocks idx))
                            "reasoning_text"
                          ) ;if
               ) ;signature
               (block (pi-thinking-block text signature))
              ) ;
          (responses-stream-state-last-reasoning-set! state text)
          (responses-stream-state-blocks-set! state
            (if idx (%replace-list-index blocks idx block) (append blocks (list block)))
          ) ;responses-stream-state-blocks-set!
          (unless idx
            (%emit state on-event "thinking_start" (length blocks))
          ) ;unless
          (%emit state
            on-event
            "thinking_delta"
            (or idx (length blocks))
            (cons 'delta reasoning)
          ) ;%emit
        ) ;let*
      ) ;when
    ) ;define

    (define (%end-thinking state on-event)
      (let ((idx (%thinking-block-index (responses-stream-state-blocks state))))
        (when idx
          (%emit state on-event "thinking_end" idx)
        ) ;when
      ) ;let
    ) ;define

    (define (append-responses-stream-text state text on-event)
      (when (and (string? text) (not (string-null? text)))
        (let* ((blocks (responses-stream-state-blocks state))
               (last-text (responses-stream-state-last-text state))
               (idx
                 (if last-text (max 0 (- (length blocks) 1)) (length blocks))
               ) ;idx
               (full (string-append (or last-text "") text))
               (block (pi-text-block full))
              ) ;
          (unless last-text
            (%end-thinking state on-event)
          ) ;unless
          (responses-stream-state-blocks-set! state
            (if last-text
              (%replace-list-index blocks idx block)
              (append blocks (list block))
            ) ;if
          ) ;responses-stream-state-blocks-set!
          (responses-stream-state-last-text-set! state full)
          (unless last-text
            (%emit state on-event "text_start" idx)
          ) ;unless
          (%emit state on-event "text_delta" idx (cons 'delta text))
        ) ;let*
      ) ;when
    ) ;define

    ;; 工具调用按 output_index 累积，只有流正常结束后才提交。
    (define (%save-tool! state idx tool)
      (let* ((tools (responses-stream-state-tools state)) (entry (cons idx tool)))
        (responses-stream-state-tools-set! state
          (if (assoc idx tools)
            (map
              (lambda (p) (if (equal? (car p) idx) entry p))
              tools
            ) ;map
            (append tools (list entry))
          ) ;if
        ) ;responses-stream-state-tools-set!
      ) ;let*
    ) ;define

    (define (%update-tool! state idx id name args done? on-event)
      (let* ((tools (responses-stream-state-tools state))
             (entry (assoc idx tools))
             (prev (if entry (cdr entry) (%make-responses-tool-state)))
             (curr-id (or id (%responses-tool-state-id prev)))
             (curr-name (or name (%responses-tool-state-name prev)))
             (prev-args (%responses-tool-state-args prev))
             (curr-args (if done? (or (%nonempty args) prev-args) (string-append prev-args args))
             ) ;curr-args
             (started? (%responses-tool-state-emitted prev))
             (start?
               (and (not started?) (or done? (not (string-null? curr-name))))
             ) ;start?
             (index (+ (length (responses-stream-state-blocks state)) (length tools)))
            ) ;
        (%save-tool! state
          idx
          (%make-responses-tool-state curr-id curr-name curr-args (or started? start?))
        ) ;%save-tool!
        (when start?
          (%emit state
            on-event
            "toolcall_start"
            index
            (cons 'id curr-id)
            (cons 'toolName curr-name)
          ) ;%emit
        ) ;when
        (when (and (not done?) (not (string-null? args)))
          (%emit state on-event "toolcall_delta" index (cons 'delta args))
        ) ;when
      ) ;let*
    ) ;define

    (define (process-responses-tool-call-delta ev state on-event)
      (when (json-object? ev)
        (%update-tool! state
          (json-ref-integer ev "output_index" 0)
          (%text ev "item_id")
          (%text ev "name")
          (json-ref-string ev "delta" "")
          #f
          on-event
        ) ;%update-tool!
      ) ;when
    ) ;define

    (define (%tool-item! obj state added? on-event)
      (let ((item (json-ref obj "item")) (idx (json-ref-integer obj "output_index" 0)))
        (when (equal? (%text item "type") "function_call")
          (if added?
            (%save-tool! state
              idx
              (%make-responses-tool-state (or (%text item "id") "")
                (or (%text item "name") "")
                ""
                #f
              ) ;%make-responses-tool-state
            ) ;%save-tool!
            (%update-tool! state
              idx
              (%text item "call_id")
              (%text item "name")
              (%text item "arguments")
              #t
              on-event
            ) ;%update-tool!
          ) ;if
        ) ;when
      ) ;let
    ) ;define

    (define (%commit-tool! state item on-event)
      (let* ((blocks (responses-stream-state-blocks state))
             (id (%responses-tool-state-id item))
             (name (%responses-tool-state-name item))
             (args (openai-parse-tool-arguments (%responses-tool-state-args item)))
            ) ;
        (responses-stream-state-blocks-set! state
          (append blocks (list (pi-tool-call-block id name args)))
        ) ;responses-stream-state-blocks-set!
        (%emit state
          on-event
          "toolcall_end"
          (length blocks)
          (cons 'id id)
          (cons 'toolName name)
        ) ;%emit
      ) ;let*
    ) ;define

    (define (finish-responses-stream state on-event)
      (let ((tools (responses-stream-state-tools state)))
        (%end-thinking state on-event)
        (when (pair? tools)
          (unless (equal? (responses-stream-state-stop-reason state) "error")
            (for-each (lambda (p) (%commit-tool! state (cdr p) on-event)) tools)
            (responses-stream-state-stop-reason-set! state "toolUse")
          ) ;unless
          (responses-stream-state-tools-set! state '())
        ) ;when
      ) ;let
    ) ;define

    (define (%usage! state obj)
      (let ((usage (%field obj "usage")))
        (when (json-object? usage)
          (responses-stream-state-usage-set! state (responses-map-usage usage))
        ) ;when
      ) ;let
    ) ;define

    (define (%terminal? event)
      (member event
        '("response.completed" "response.incomplete" "response.failed" "error")
      ) ;member
    ) ;define

    (define* (process-responses-chunk obj state on-event (on-failure #f))
      (when (json-object? obj)
        (let ((event (json-ref-string obj "type" #f)))
          (%usage! state obj)
          (cond ((member event '("response.output_text.delta"
                                 "response.text.delta"))
                 (append-responses-stream-text state (json-ref-string obj "delta" "") on-event)
                ) ;
                ((member event
                   '("response.reasoning_text.delta"
                     "response.reasoning_summary_text.delta")
                 ) ;member
                 (append-responses-stream-reasoning state
                   (json-ref-string obj "delta" "")
                   on-event
                 ) ;append-responses-stream-reasoning
                ) ;
                ((equal? event "response.function_call_arguments.delta")
                 (process-responses-tool-call-delta obj state on-event)
                ) ;
                ((equal? event "response.output_item.added")
                 (%tool-item! obj state #t on-event)
                ) ;
                ((member event
                   '("response.output_item.done"
                     "response.function_call_arguments.done")
                 ) ;member
                 (%tool-item! obj state #f on-event)
                ) ;
                ((%terminal? event)
                 (%usage! state (json-ref obj "response"))
                 (cond ((member event '("response.failed" "error")) (%fail! obj state on-failure))
                       (else
                         (responses-stream-state-stop-reason-set! state
                           (responses-map-stop-reason (if (equal? event "response.incomplete") "incomplete" "completed")
                           ) ;responses-map-stop-reason
                         ) ;responses-stream-state-stop-reason-set!
                       ) ;else
                 ) ;cond
                ) ;
                (else #f)
          ) ;cond
        ) ;let
      ) ;when
    ) ;define*

    ;; 终态后不再消费附加帧，包括 payload_truncated 和 [DONE]。
    (define* (make-responses-stream-decoder state on-event (on-failure #f))
      (let ((terminated? #f))
        (define (finish!)
          (set! terminated? #t)
          (finish-responses-stream state on-event)
        ) ;define
        (make-sse-decoder
          (lambda (ev)
            (let ((data (sse-event-data ev)))
              (cond
               ((or terminated? (not (string? data))) #f)
               ((string=? (string-trim data) "[DONE]") (finish!))
               (else
                 (let ((obj (%parse-json data)))
                   (process-responses-chunk obj state on-event on-failure)
                   (when (%terminal? (%field obj "type"))
                     (finish!)
                   ) ;when
                 ) ;let
               ) ;else
              ) ;cond
            ) ;let
          ) ;lambda
        ) ;make-sse-decoder
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
