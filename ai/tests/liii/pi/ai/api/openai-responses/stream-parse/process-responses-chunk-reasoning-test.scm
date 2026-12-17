;; process-responses-chunk（reasoning 与正文交错）
;; 验证正文开始时不关闭思考块，整个 turn 始终复用同一个 thinking 块，
;; thinking_end 仅由 finish-responses-stream 在流末发出一次。
;;
;; 语法
;; ----
;; (process-responses-chunk json-obj stream-state on-event [on-failure])
;;
;; 参数
;; ----
;; json-obj : alist
;; 已解析的 Responses 事件 JSON 对象。
;; stream-state : responses-stream-state
;; 可变流状态记录。
;; on-event : procedure | #f
;; 接收流式事件的回调；为 #f 时不派发事件。
;; on-failure : procedure | #f
;; 失败事件回调，可选。
;;
;; 返回值
;; ----
;; 未指定
;; 通过副作用更新流状态与派发事件。

(import (liii check)
  (liii json)
  (liii string)
  (liii list)
  (liii pi ai message)
  (liii pi ai api openai-responses stream-state)
  (liii pi ai api openai-responses stream-parse)
) ;import

(check-set-mode! 'report-failed)

(define (make-state)
  (make-responses-stream-state '() #f '() "stop" #f '())
) ;define

(define (types events)
  (map (lambda (ev) (cdr (assoc 'type ev))) events)
) ;define

(define (reasoning-delta text)
  (string->json (string-append "{\"type\":\"response.reasoning_text.delta\",\"delta\":\""
                  text
                  "\"}"
                ) ;string-append
  ) ;string->json
) ;define

(define (text-delta text)
  (string->json (string-append "{\"type\":\"response.output_text.delta\",\"delta\":\""
                  text
                  "\"}"
                ) ;string-append
  ) ;string->json
) ;define

;; 跨事件交错：reasoning → 正文 → 再 reasoning，全程复用同一个 thinking 块
(let* ((state (make-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-responses-chunk (reasoning-delta "前半") state emit)
  (process-responses-chunk (text-delta "正文") state emit)
  (set! events '())
  (process-responses-chunk (reasoning-delta "后半") state emit)
  ;; 第二段推理追加到同一活动块，只派发 thinking_delta（不另开 thinking_start）
  (check (types events) => '("thinking_delta"))
  (let ((thinks (filter pi-thinking-block? (responses-stream-state-blocks state))))
    (check (length thinks) => 1)
    (check (pi-thinking-block-thinking (car thinks)) => "前半后半")
  ) ;let
) ;let*

;; 正文开始不关闭思考块：正文事件之间不出现 thinking_end
(let* ((state (make-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-responses-chunk (reasoning-delta "推理") state emit)
  (set! events '())
  (process-responses-chunk (text-delta "正文一") state emit)
  (process-responses-chunk (text-delta "正文二") state emit)
  ;; 正文事件序列只含 text_start + text_delta，不含 thinking_end
  (check (types events) => '("text_start" "text_delta" "text_delta"))
) ;let*

;; finish-responses-stream 仅在流末派发一次 thinking_end，关闭唯一 thinking 块
(let* ((state (make-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-responses-chunk (reasoning-delta "第一段") state emit)
  (process-responses-chunk (text-delta "正文") state emit)
  (process-responses-chunk (reasoning-delta "第二段") state emit)
  (set! events '())
  (finish-responses-stream state emit)
  (check (filter (lambda (t) (equal? t "thinking_end")) (types events))
    =>
    '("thinking_end")
  ) ;check
) ;let*

;; 纯思考无正文：finish 仍派发 thinking_end 结束思考块
(let* ((state (make-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-responses-chunk (reasoning-delta "纯思考") state emit)
  (set! events '())
  (finish-responses-stream state emit)
  (check (types events) => '("thinking_end"))
) ;let*

;; 无思考块时 finish 不派发 thinking_end
(let* ((state (make-state))
       (events '())
       (emit
         (lambda (ev) (set! events (append events (list ev))))
       ) ;emit
      ) ;
  (process-responses-chunk (text-delta "正文") state emit)
  (set! events '())
  (finish-responses-stream state emit)
  (check (filter (lambda (t) (equal? t "thinking_end")) (types events)) => '())
) ;let*

(check-report)
