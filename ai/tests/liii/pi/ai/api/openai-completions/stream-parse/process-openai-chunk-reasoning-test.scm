;; process-openai-chunk（reasoning 与正文交错）
;; 验证同一 chunk 内 reasoning_content 与 content 的处理顺序，以及 thinking 与正文
;; 交错时整个 turn 始终复用同一个 thinking 块（对齐上游 openai-completions.ts 的
;; ensureThinkingBlock / ensureTextBlock 双指针模型）。
;;
;; 语法
;; ----
;; (process-openai-chunk json-obj stream-state on-event)
;;
;; 参数
;; ----
;; json-obj : alist
;; 已解析的 chunk JSON 对象。
;; stream-state : openai-stream-state
;; 可变流状态记录。
;; on-event : procedure | #f
;; 接收流式事件的回调；为 #f 时不派发事件。
;;
;; 返回值
;; ----
;; 未指定
;; 通过副作用更新流状态与派发事件。

(import (liii check)
  (liii string)
  (liii list)
  (liii pi ai message)
  (liii pi ai api openai-completions stream-parse)
  (liii pi ai api openai-completions stream-state)
) ;import

(check-set-mode! 'report-failed)

(define (chunk reasoning content)
  (let ((delta-args '()))
    (when (and (string? reasoning) (not (string-null? reasoning)))
      (set! delta-args (cons (cons "reasoning_content" reasoning) delta-args))
    ) ;when
    (when (and (string? content) (not (string-null? content)))
      (set! delta-args (cons (cons "content" content) delta-args))
    ) ;when
    (list
      (cons "choices"
        (vector (list (cons "index" 0) (cons "delta" (reverse delta-args))))
      ) ;cons
    ) ;list
  ) ;let
) ;define

(define (types events)
  (map (lambda (ev) (cdr (assoc 'type ev))) events)
) ;define

;; 同一 chunk 内 reasoning + 非空 content：reasoning 先处理、content 后处理，
;; 且只派发一次 thinking_start；正文开始不关闭思考块。
(let* ((stream-state (make-openai-stream-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-openai-chunk (chunk "Sum" #f) stream-state emit)
  (process-openai-chunk (chunk "marize it." "正文") stream-state emit)
  (check (types events)
    =>
    '("thinking_start" "thinking_delta" "thinking_delta" "text_start"
      "text_delta")
  ) ;check
  ;; 两块：thinking 在前、text 在后；thinking 块文本完整拼接
  (check (length (openai-stream-state-blocks stream-state)) => 2)
  (check (pi-thinking-block-thinking (car (openai-stream-state-blocks stream-state)))
    =>
    "Summarize it."
  ) ;check
  (check (pi-text-block-text (cadr (openai-stream-state-blocks stream-state)))
    =>
    "正文"
  ) ;check
) ;let*

;; 跨 chunk 交错：reasoning → 正文 → 再 reasoning，全程复用同一个 thinking 块
;; （对齐上游：content 开始不关闭 thinking，thinking_end 仅由 finish 发出）
(let* ((stream-state (make-openai-stream-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-openai-chunk (chunk "前半" #f) stream-state emit)
  (process-openai-chunk (chunk #f "正文") stream-state emit)
  (set! events '())
  (process-openai-chunk (chunk "后半" #f) stream-state emit)
  ;; 第二段推理追加到同一活动块，只派发 thinking_delta（不另开 thinking_start）
  (check (types events) => '("thinking_delta"))
  (check (cdr (assoc 'delta (car events))) => "后半")
  (let ((thinks (filter pi-thinking-block? (openai-stream-state-blocks stream-state))))
    (check (length thinks) => 1)
    (check (pi-thinking-block-thinking (car thinks)) => "前半后半")
  ) ;let
) ;let*

;; finish-openai-stream 仅在流末派发一次 thinking_end，关闭唯一 thinking 块
(let* ((stream-state (make-openai-stream-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-openai-chunk (chunk "第一段" #f) stream-state emit)
  (process-openai-chunk (chunk #f "正文") stream-state emit)
  (process-openai-chunk (chunk "第二段" #f) stream-state emit)
  (set! events '())
  (finish-openai-stream stream-state emit)
  (check (filter (lambda (t) (equal? t "thinking_end")) (types events))
    =>
    '("thinking_end")
  ) ;check
) ;let*

;; 纯思考无正文：finish 仍派发 thinking_end 结束思考块
(let* ((stream-state (make-openai-stream-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-openai-chunk (chunk "纯思考" #f) stream-state emit)
  (set! events '())
  (finish-openai-stream stream-state emit)
  (check (types events) => '("thinking_end"))
) ;let*

;; 无思考块时 finish 不派发 thinking_end
(let* ((stream-state (make-openai-stream-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-openai-chunk (chunk #f "正文") stream-state emit)
  (set! events '())
  (finish-openai-stream stream-state emit)
  (check (filter (lambda (t) (equal? t "thinking_end")) (types events)) => '())
) ;let*

(check-report)
