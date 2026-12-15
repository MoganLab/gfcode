;; pi-execute-tool-calls-with-status 并行分发协议
;; 默认并行分发：preflight（tool_call 钩子与 tool_execution_start）按源顺序
;; 串行；tool_execution_end 按完成顺序发出；toolResult 消息（message_start/
;; message_end）整批落定后按 assistant 源顺序统一提交。
;;
;; 语法
;; ----
;; (pi-execute-tool-calls-with-status tool-calls emit timeout opt-config)
;;
;; 参数
;; ----
;; tool-calls : list?，工具调用块列表。
;; emit : procedure?，事件派发过程，记录事件顺序。
;; opt-config : list?，含 execute-tool-call / emit-extension-event 的配置。
;;
;; 返回值
;; ----
;; (values list? boolean?)，结果消息按源顺序排列；批次终止标记为布尔值。
;; 全局 tool-execution 为 sequential 时事件恢复逐个交替的串行顺序。

(import (scheme base)
  (liii check)
  (liii list)
  (liii pi agent tools)
  (liii pi ai message)
  (liii pi ai tools result)
) ;import

(check-set-mode! 'report-failed)

(define calls
  (list '((id . "c1") (name . "toolA") (arguments))
    '((id . "c2") (name . "toolB") (arguments))
    '((id . "c3") (name . "toolC") (arguments))
  ) ;list
) ;define

(define (make-recorder)
  (let ((events '()))
    (cons
      (lambda (ev-type . args) (set! events (cons (cons ev-type args) events)) #t)
      (lambda () (reverse events))
    ) ;cons
  ) ;let
) ;define

;; 1. 并行分发：start 全部先行（preflight 串行），end 随后，
;;    message_start/message_end 整批落定后按源顺序统一提交
(let* ((rec (make-recorder))
       (emit (car rec))
       (cfg
         (list
           (cons 'execute-tool-call
             (lambda (name args . opts) (pi-tool-result (string-append "res:" name) #f))
           ) ;cons
         ) ;list
       ) ;cfg
      ) ;
  (let-values (((msgs term?) (pi-execute-tool-calls-with-status calls emit 10 cfg)))
    (check (map pi-tool-result-message-tool-name msgs)
      =>
      '("toolA" "toolB" "toolC")
    ) ;check
    (check term? => #f)
    (let ((types (map car ((cdr rec)))))
      (check types
        =>
        '(tool_execution_start tool_execution_start tool_execution_start
           tool_execution_end tool_execution_end tool_execution_end
           message_start message_end message_start message_end message_start
           message_end)
      ) ;check
    ) ;let
  ) ;let-values
) ;let*

;; 2. 全局 sequential：事件恢复逐个交替（start → end → message）
(let* ((rec (make-recorder))
       (emit (car rec))
       (cfg
         (list (cons 'execute-tool-call (lambda (name args . opts) (pi-tool-result "ok" #f)))
           (cons 'tool-execution 'sequential)
         ) ;list
       ) ;cfg
       (two (list (car calls) (cadr calls)))
      ) ;
  (pi-execute-tool-calls-with-status two emit 10 cfg)
  (let ((types (map car ((cdr rec)))))
    (check types
      =>
      '(tool_execution_start tool_execution_end message_start message_end
         tool_execution_start tool_execution_end message_start message_end)
    ) ;check
  ) ;let
) ;let*

;; 3. preflight 钩子按源顺序逐个调用（即使并行分发）
(let* ((hook-order '())
       (cfg
         (list (cons 'execute-tool-call (lambda (name args . opts) (pi-tool-result "ok" #f)))
           (cons 'emit-extension-event
             (lambda (ev-type payload)
               (when (eq? ev-type 'tool_call)
                 (set! hook-order (cons (cdr (assq 'name payload)) hook-order))
               ) ;when
               '((action . continue))
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;cfg
      ) ;
  (pi-execute-tool-calls-with-status calls #f 10 cfg)
  (check (reverse hook-order) => '("toolA" "toolB" "toolC"))
) ;let*

;; 4. preflight 阶段 terminate：后续调用不执行，全部落定跳过消息
(let* ((exec-count 0)
       (cfg
         (list
           (cons 'execute-tool-call
             (lambda (name args . opts)
               (set! exec-count (+ exec-count 1))
               (pi-tool-result "ok" #f)
             ) ;lambda
           ) ;cons
           (cons 'emit-extension-event
             (lambda (ev-type payload)
               (if (equal? (cdr (assq 'name payload)) "toolA")
                 '((action . block) (reason . "stop batch") (terminate . #t))
                 '((action . continue))
               ) ;if
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;cfg
      ) ;
  (let-values (((msgs term?) (pi-execute-tool-calls-with-status calls #f 10 cfg)))
    (check exec-count => 0)
    (check term? => #t)
    (check (length msgs) => 3)
    (check
      (pi-text-block-text (car (pi-tool-result-message-content (cadr msgs))))
      =>
      "Tool call skipped: previous tool call terminated the run"
    ) ;check
    (check
      (pi-text-block-text (car (pi-tool-result-message-content (caddr msgs))))
      =>
      "Tool call skipped: previous tool call terminated the run"
    ) ;check
  ) ;let-values
) ;let*

;; 5. 单个工具执行抛异常：转为该调用的错误结果，不中断整批（对齐 #3084）
(let* ((cfg
         (list
           (cons 'execute-tool-call
             (lambda (name args . opts)
               (if (equal? name "toolB")
                 (error 'value-error "boom in toolB")
                 (pi-tool-result (string-append "res:" name) #f)
               ) ;if
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;cfg
      ) ;
  (let-values (((msgs term?) (pi-execute-tool-calls-with-status calls #f 10 cfg)))
    (check (length msgs) => 3)
    (check (pi-tool-result-message-is-error (car msgs)) => #f)
    (check (pi-tool-result-message-is-error (cadr msgs)) => #t)
    (check (pi-tool-result-message-is-error (caddr msgs)) => #f)
    (check term? => #f)
  ) ;let-values
) ;let*

(check-report)
