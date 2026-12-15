;; pi-execute-tool-calls-with-status 并行分发中的 abort
;; 并行分发的执行阶段逐个启动前检查中止信号：执行中触发 abort 后，
;; 未启动的调用不执行、落定为中止错误结果；结果消息仍按源顺序齐全。
;;
;; 语法
;; ----
;; (pi-execute-tool-calls-with-status tool-calls emit timeout opt-config)
;;
;; 参数
;; ----
;; opt-config : list?，含 execute-tool-call。
;; 中止信号经 pi-abort-arm-chan! 注入，首个工具执行时发送。
;;
;; 返回值
;; ----
;; (values list? boolean?)，首个结果正常、其余为
;; "Tool call aborted by user" 错误消息；批次终止标记 #f。

(import (scheme base)
  (liii go)
  (liii check)
  (liii pi ai abort)
  (liii pi ai message)
  (liii pi agent tools)
  (liii pi ai tools result)
) ;import

(check-set-mode! 'report-failed)

(define calls
  (list '((id . "c1") (name . "toolA") (arguments))
    '((id . "c2") (name . "toolB") (arguments))
    '((id . "c3") (name . "toolC") (arguments))
  ) ;list
) ;define

;; 首个工具执行时触发 abort：其余调用不启动，落定为中止错误结果
(let* ((ch (make-chan 1))
       (exec-count 0)
       (exec (lambda (name args . opts)
               (set! exec-count (+ exec-count 1))
               (chan-send! ch 'abort 0)
               (pi-tool-result "out-1" #f)
             ) ;lambda
       ) ;exec
       (cfg (list (cons 'execute-tool-call exec)))
      ) ;
  (pi-abort-arm-chan! ch)
  (let-values (((msgs term?) (pi-execute-tool-calls-with-status calls #f 10 cfg)))
    (check exec-count => 1)
    (check (length msgs) => 3)
    (check (pi-tool-result-message-is-error (car msgs)) => #f)
    (check
      (pi-text-block-text (car (pi-tool-result-message-content (car msgs))))
      =>
      "out-1"
    ) ;check
    (check (pi-tool-result-message-is-error (cadr msgs)) => #t)
    (check
      (pi-text-block-text (car (pi-tool-result-message-content (cadr msgs))))
      =>
      "Tool call aborted by user"
    ) ;check
    (check (pi-tool-result-message-is-error (caddr msgs)) => #t)
    (check
      (pi-text-block-text (car (pi-tool-result-message-content (caddr msgs))))
      =>
      "Tool call aborted by user"
    ) ;check
    (check term? => #f)
  ) ;let-values
  (pi-abort-reset!)
) ;let*

(check-report)
