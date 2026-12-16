;; pi-execute-tool-calls（isError 收敛为严格布尔）
;; 执行器 / 扩展工具返回的 isError 可能是字符串 "false"、符号 'false 等
;; 非布尔值：这些值在 Scheme 里是真值，会把成功调用误标为错误。落定阶段
;; 统一收敛为布尔，仅 #t / "true" / 'true 视为错误，toolResult 消息与
;; tool_result / tool_execution_end 扩展事件保持一致。
;;
;; 语法
;; ----
;; (pi-execute-tool-calls tool-calls emit timeout (opt-config #f))
;;
;; 参数
;; ----
;; tool-calls : list?，待执行的工具调用块列表。
;; emit : (or procedure? #f)，事件派发过程。
;; timeout : real?，工具执行超时时间（秒）。
;; opt-config : list?，含 execute-tool-call / emit-extension-event 配置。
;;
;; 返回值
;; ----
;; list?，与调用等长的结果消息列表；每条消息的 is-error 为严格布尔值，
;; 扩展事件的 isError 字段同样为严格布尔值。

(import (scheme base)
  (liii check)
  (liii pi agent tools)
  (liii pi ai message)
  (liii pi ai tools result)
) ;import

(check-set-mode! 'report-failed)

(define call '((id . "c1") (name . "write") (arguments)))

(define (run raw-res)
  (let* ((events '())
         (cfg
           (list (cons 'execute-tool-call (lambda (name args . opts) raw-res))
             (cons 'emit-extension-event
               (lambda (event-type payload)
                 (set! events (cons (cons event-type payload) events))
                 '((action . continue))
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;cfg
         (msgs (pi-execute-tool-calls (list call) #f 10 cfg))
         (msg (car msgs))
         (end-payload (cdr (assq 'tool_execution_end events)))
         (res-payload (cdr (assq 'tool_result events)))
        ) ;
    (list (pi-tool-result-message-is-error msg)
      (cdr (assoc 'isError end-payload))
      (cdr (assoc 'isError res-payload))
    ) ;list
  ) ;let*
) ;define

;; 1. 字符串 "false" / 符号 'false：成功调用不得被误标为错误
(for-each
  (lambda (raw-res)
    (let ((vals (run raw-res)))
      (check (car vals) => #f)
      (check (cadr vals) => #f)
      (check (caddr vals) => #f)
    ) ;let
  ) ;lambda
  (list (list (cons 'content "ok") (cons 'isError "false"))
    (list (cons 'content "ok") (cons 'isError 'false))
    (list (cons 'content "ok") (cons 'isError #f))
  ) ;list
) ;for-each

;; 2. 字符串 "true" / 符号 'true / #t：如实标记为错误
(for-each
  (lambda (raw-res)
    (let ((vals (run raw-res)))
      (check (car vals) => #t)
      (check (cadr vals) => #t)
      (check (caddr vals) => #t)
    ) ;let
  ) ;lambda
  (list (list (cons 'content "boom") (cons 'isError "true"))
    (list (cons 'content "boom") (cons 'isError 'true))
    (list (cons 'content "boom") (cons 'isError #t))
  ) ;list
) ;for-each

;; 3. 执行器直接返回 toolResult 消息：非布尔 is-error 同样收敛
(let ((vals (run (pi-tool-result-message "c1" "write" "ok" "false"))))
  (check (car vals) => #f)
  (check (cadr vals) => #f)
  (check (caddr vals) => #f)
) ;let

;; 4. pi-tool-result 的布尔语义不变
(let ((vals (run (pi-tool-result "boom" #t))))
  (check (car vals) => #t)
  (check (cadr vals) => #t)
  (check (caddr vals) => #t)
) ;let

(check-report)
