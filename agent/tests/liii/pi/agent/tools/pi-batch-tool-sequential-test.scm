;; pi-execute-tool-calls-with-status 工具级 sequential 覆盖
;; 批次内任一工具定义声明 execution-mode 'sequential（经 tool-resolver
;; 解析，如 questionnaire）时整批串行：事件恢复逐个交替的串行顺序。
;;
;; 语法
;; ----
;; (pi-execute-tool-calls-with-status tool-calls emit timeout opt-config)
;;
;; 参数
;; ----
;; opt-config : list?，含 execute-tool-call 与 tool-resolver。
;; tool-resolver : procedure?，按名返回 pi-tool-definition 或 #f。
;;
;; 返回值
;; ----
;; (values list? boolean?)，结果消息按源顺序排列。
;; 含 sequential 工具的批次事件为 start → end → message 逐个交替；
;; 全 parallel 批次为 start 先行、message 统一提交。

(import (scheme base)
  (liii check)
  (liii pi agent tools)
  (liii pi ai tools definition)
  (liii pi ai tools result)
) ;import

(check-set-mode! 'report-failed)

(define calls
  (list '((id . "c1") (name . "fastA") (arguments))
    '((id . "c2") (name . "ask") (arguments))
  ) ;list
) ;define

(define (resolver name)
  (pi-tool-definition name
    "d"
    '()
    (lambda args "ok")
    ""
    '()
    (if (equal? name "ask") 'sequential #f)
  ) ;pi-tool-definition
) ;define

(define (make-cfg)
  (list (cons 'execute-tool-call (lambda (name args . opts) (pi-tool-result "ok" #f)))
    (cons 'tool-resolver resolver)
  ) ;list
) ;define

;; 1. 批次混入 sequential 工具：整批串行（事件逐个交替）
(let* ((events '())
       (emit (lambda (ev-type . args) (set! events (cons ev-type events)) #t))
      ) ;
  (pi-execute-tool-calls-with-status calls emit 10 (make-cfg))
  (check (reverse events)
    =>
    '(tool_execution_start tool_execution_end message_start message_end
       tool_execution_start tool_execution_end message_start message_end)
  ) ;check
) ;let*

;; 2. 同一 resolver 下不含 sequential 工具的批次：并行分发协议
(let* ((events '())
       (emit (lambda (ev-type . args) (set! events (cons ev-type events)) #t))
       (only-fast (list (car calls) '((id . "c3") (name . "fastB") (arguments))))
      ) ;
  (pi-execute-tool-calls-with-status only-fast emit 10 (make-cfg))
  (check (reverse events)
    =>
    '(tool_execution_start tool_execution_start tool_execution_end
       tool_execution_end message_start message_end message_start message_end)
  ) ;check
) ;let*

(check-report)
