;; 并行工具执行端到端测试
;; 验证默认 gfsh 的真实并发、完成顺序、源顺序结果、abort、
;; 后台进程持管道不悬挂与默认配置注入。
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
;; 已启动命令被及时清理，未启动调用不再执行。shell 已退出而后台
;; 子孙仍持管道时，命令立即返回、后台子孙被清理（POSIX pgrep 断言）。
;; pi-make-base-config 产出的默认配置自带 parallel-runner。

(set! *load-path*
  (append '("code" "agent" "." "../code" "../agent") *load-path*)
) ;set!
(import (scheme base)
  (scheme file)
  (scheme time)
  (liii check)
  (liii list)
  (liii go)
  (liii os)
  (liii path)
  (liii subprocess)
  (liii either)
  (liii string)
  (liii time)
  (liii uuid)
  (liii pi ai abort)
  (liii pi ai config runtime)
  (liii pi ai message)
  (liii pi agent tools)
  (liii pi code core tools)
  (liii pi code core tools parallel)
  (liii pi code config base)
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
       (calls (list (bash-call "a1" "printf 'go\\n'; sleep 30") (bash-call "a2" "sleep 30"))
       ) ;calls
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
    (check (< elapsed 10) => #t)
  ) ;let
  (pi-abort-reset!)
) ;let*

;; 后台进程持管道：shell 已退出、后台 sleep 仍持 stdout，命令必须
;; 立即返回不悬挂（上游 #5303/#11613 的 gfcode 变体）。POSIX-only；
;; 后台子孙 PID 落盘后用 kill -0 断言确实已被 kill-tree 清理。
(when (not (os-windows?))
  (let* ((pid-file (path->string (path-join (path-temp-dir) (uuid4))))
         (command (string-append "sh -c 'sleep 5 & printf '%s $! > \\\"" pid-file "\\\"; wait'")
         ) ;command
         (started (current-jiffy))
         (messages (pi-execute-tool-calls (list (bash-call "bg" command)) #f 20 (make-cfg #t))
         ) ;messages
         (elapsed (/ (- (current-jiffy) started) (jiffies-per-second)))
        ) ;
    (check (map pi-tool-result-message-is-error messages) => '(#f))
    (check (msg-text (car messages)) => "")
    (check-true (< elapsed 3))
    (let ((pid (call-with-input-file pid-file (lambda (port) (read port)))))
      (check-true (number? pid))
      (when (number? pid)
        (check-true
          (either-left? (run-either (list "/bin/kill" "-0" (number->string pid)) :stderr 'capture)
          ) ;either-left?
        ) ;check-true
      ) ;when
    ) ;let
    (delete-file pid-file)
  ) ;let*
) ;when

;; 默认配置注入：pi-make-base-config 产出的 cfg 自带 parallel-runner，
;; 两条 sleep 并发提速（功能开关真正生效）。
(let* ((cfg (pi-make-base-config #f #f #f #f #f #f #f #f #f #f #f #f #f '() #f '() #t #f)
       ) ;cfg
       (runner (pi-cfg-ref cfg 'parallel-runner))
       (calls (list (bash-call "d1" "sleep 1; echo one") (bash-call "d2" "sleep 1; echo two"))
       ) ;calls
       (started (current-jiffy))
       (messages (pi-execute-tool-calls calls #f 20 cfg))
       (elapsed (/ (- (current-jiffy) started) (jiffies-per-second)))
      ) ;
  (check-true (procedure? runner))
  (check (map pi-tool-result-message-tool-call-id messages) => '("d1" "d2"))
  (check (map pi-tool-result-message-is-error messages) => '(#f #f))
  (check-true (< elapsed 2.5))
) ;let*

(check-report)
