;; pi-execute-tool-calls（非法返回值形状回归，#259）
;; 执行器返回裸字符串 / #f / vector 等非结果对象形状时，仅该调用
;; 落定为可读错误结果，整批不崩溃：其余调用的结果与事件全部保留。
;; 覆盖 inline 回退与自定义 parallel-runner 的 settle 回调两条路径。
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
;; opt-config : list?，含 execute-tool-call / parallel-runner 配置。
;;
;; 返回值
;; ----
;; list?，与调用等长的结果消息列表。非法形状的调用对应消息
;; isError=#t，文本含 "invalid result shape"；正常调用的结果不受影响。

(import (scheme base)
  (liii check)
  (liii string)
  (liii pi agent tools)
  (liii pi ai message)
  (liii pi ai tools result)
) ;import

(check-set-mode! 'report-failed)

(define calls
  (list '((id . "c1") (name . "good") (arguments))
    '((id . "c2") (name . "bad") (arguments))
  ) ;list
) ;define

(define (msg-text msg)
  (pi-text-block-text (car (pi-tool-result-message-content msg)))
) ;define

;; 1. inline 路径：good 正常返回，bad 返回非法形状 → 整批 2 条消息，
;;    bad 为可读错误，good 结果保留
(for-each
  (lambda (bad-res)
    (let* ((cfg (list (cons 'execute-tool-call
                        (lambda (name args . opts)
                          (if (equal? name "good")
                            (pi-tool-result "good-result" #f)
                            bad-res
                          ) ;if
                        ) ;lambda
                      ) ;cons
                ) ;list
             ) ;cfg
             (msgs (pi-execute-tool-calls calls #f 10 cfg))
            ) ;
      (check (length msgs) => 2)
      (check (pi-tool-result-message-is-error (car msgs)) => #f)
      (check (msg-text (car msgs)) => "good-result")
      (check (pi-tool-result-message-is-error (cadr msgs)) => #t)
      (check-true (string-contains (msg-text (cadr msgs)) "invalid result shape"))
    ) ;let*
  ) ;lambda
  (list "raw string" #f #(1 2) 42)
) ;for-each

;; 2. 事件完整性：两个 start、两个 end、两对 message_start/end 均发出
(let* ((events '())
       (cfg (list (cons 'execute-tool-call (lambda (name args . opts) "raw string"))))
       (msgs (pi-execute-tool-calls calls
               (lambda args (set! events (cons (car args) events)))
               10
               cfg
             ) ;pi-execute-tool-calls
       ) ;msgs
      ) ;
  (check (length msgs) => 2)
  (check (reverse events)
    =>
    '(tool_execution_start tool_execution_start
       tool_execution_end tool_execution_end
       message_start message_end message_start message_end
     ) ;quote
  ) ;check
) ;let*

;; 3. 自定义 parallel-runner 路径：settle 回调收到非法形状同样降级
(let* ((cfg (list (cons 'parallel-runner
                    (lambda (ready exec-opts-fn emit settle-fn timeout)
                      (map (lambda (entry) (settle-fn entry (cons "raw string" 0)))
                        ready
                      ) ;map
                    ) ;lambda
                  ) ;cons
            ) ;list
       ) ;cfg
       (msgs (pi-execute-tool-calls calls #f 10 cfg))
      ) ;
  (check (length msgs) => 2)
  (check (pi-tool-result-message-is-error (car msgs)) => #t)
  (check (pi-tool-result-message-is-error (cadr msgs)) => #t)
  (check-true (string-contains (msg-text (car msgs)) "invalid result shape"))
) ;let*

(check-report)
