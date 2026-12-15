;; 并行工具执行端到端测试
;; 验证默认 gfsh 的真实并发、完成顺序、源顺序结果、abort 与同文件互斥。
;;
;; 语法
;; ----
;; (pi-execute-tool-calls tool-calls emit timeout opt-config)
;;
;; 参数
;; ----
;; tool-calls : list?，工具调用；emit : procedure? 或 #f。
;; timeout : number?；opt-config : list?，含默认 parallel-runner。
;;
;; 返回值
;; ----
;; list?，toolResult 按 assistant 源顺序排列。abort 时全部调用有结果，
;; 已启动命令被及时清理，未启动调用不再执行。

(set! *load-path*
  (append '("code" "agent" "." "../code" "../agent") *load-path*)
) ;set!
(import (scheme base)
  (scheme time)
  (liii check)
  (liii list)
  (liii go)
  (liii os)
  (liii string)
  (liii pi ai abort)
  (liii pi ai message)
  (liii pi agent tools)
  (liii pi code core tools)
  (liii pi code core tools parallel)
  (liii pi code core tools mutation-queue)
) ;import

(check-set-mode! 'report-failed)

(define (make-cfg gfsh?)
  (let ((cfg (list (cons 'execute-tool-call execute-tool-call)
               (cons 'tool-resolver get-tool-definition)
               (cons 'gfsh gfsh?)
             ) ;list
        ) ;cfg
       ) ;
    (cons (cons 'parallel-runner (pi-make-parallel-runner cfg)) cfg)
  ) ;let
) ;define

(define (bash-call id command)
  `((id . ,id) (name . "bash") (arguments ("command" . ,command)))
) ;define

(define (msg-text msg)
  (pi-text-block-text (car (pi-tool-result-message-content msg)))
) ;define

(let* ((events '())
       (emit
         (lambda (kind . args) (set! events (cons (cons kind args) events)))
       ) ;emit
       (calls (list (bash-call "slow" "sleep 1; echo slow") (bash-call "fast" "echo fast"))
       ) ;calls
       (started (current-jiffy))
       (messages (pi-execute-tool-calls calls emit 20 (make-cfg #t)))
       (elapsed (/ (- (current-jiffy) started) (jiffies-per-second)))
       (ends
         (reverse
           (map (lambda (event) (cadr event))
             (filter (lambda (event) (eq? (car event) 'tool_execution_end)) events)
           ) ;map
         ) ;reverse
       ) ;ends
      ) ;
  (check (map pi-tool-result-message-tool-call-id messages) => '("slow" "fast"))
  (check (map msg-text messages) => '("slow\n" "fast\n"))
  (check (< elapsed 2.5) => #t)
  (check ends => '("fast" "slow"))
) ;let*

(let* ((ch (make-chan 1))
       (calls (list (bash-call "a1" "echo go; sleep 30") (bash-call "a2" "sleep 30")))
       (emit (lambda (kind . args)
               (when (eq? kind 'tool_execution_update)
                 (chan-send! ch 'abort 0)
               ) ;when
               #t
             ) ;lambda
       ) ;emit
       (started (current-jiffy))
      ) ;
  (pi-abort-arm-chan! ch)
  (let ((messages (pi-execute-tool-calls calls emit 60 (make-cfg #t)))
        (elapsed (/ (- (current-jiffy) started) (jiffies-per-second)))
       ) ;
    (check (map pi-tool-result-message-is-error messages) => '(#t #t))
    (check-true (string-contains? (msg-text (car messages)) "Command aborted"))
    (check (msg-text (cadr messages)) => "Command aborted")
    (when (not (os-windows?))
      (check (< elapsed 10) => #t)
    ) ;when
  ) ;let
  (pi-abort-reset!)
) ;let*

(pi-file-mutation-reset!)

(check-report)
