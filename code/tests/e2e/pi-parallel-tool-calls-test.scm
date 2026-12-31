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
;; 子孙仍持管道但没有可读输出时，保留退出结果。中止持续输出的命令时清理同组进程。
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

;; 用原生 bash 验证真实的管道继承。后台进程不输出时不应等待它关闭 stdout。
(unless (os-windows?)
  (let* ((started (current-jiffy))
         (calls (list (bash-call "quiet" "sleep 4 & echo ready; exit 0")
                  (bash-call "next" "echo next")
                ) ;list
         ) ;calls
         (messages (pi-execute-tool-calls calls #f 10 (make-cfg #f)))
         (elapsed (/ (- (current-jiffy) started) (jiffies-per-second)))
        ) ;
    (check (map pi-tool-result-message-is-error messages) => '(#f #f))
    (check (map msg-text messages) => '("ready\n" "next\n"))
    (check-true (< elapsed 3))
  ) ;let*
) ;unless

;; 持续写入者通过就绪标记通知调度器中止。保留 PID 存活检查，避免只检查文案。
(unless (os-windows?)
  (let* ((pid-file (path->string (path-join (path-temp-dir) (uuid4))))
         (command (string-append "python3 -c 'import os, signal\n"
                    "signal.alarm(6)\n"
                    "while True: os.write(1, b\"writer\\n\" * 1024)' & "
                    "echo $! > \"" pid-file "\"; wait"
                  ) ;string-append
         ) ;command
         (ch (make-chan 1))
         (emit (lambda (kind . args)
                 (when (eq? kind 'tool_execution_update)
                   (chan-send! ch 'abort 0)
                 ) ;when
               ) ;lambda
         ) ;emit
        ) ;
    (dynamic-wind (lambda () (pi-abort-arm-chan! ch))
      (lambda ()
        (let* ((calls (list (bash-call "writer" command)))
               (messages (pi-execute-tool-calls calls emit 10 (make-cfg #f)))
               (pid (call-with-input-file pid-file read))
              ) ;
          (check (map pi-tool-result-message-is-error messages) => '(#t))
          (check-true (string-contains? (msg-text (car messages)) "Command aborted"))
          (check-true (number? pid))
          (let loop
            ((left 50))
            (let ((gone?
                    (either-left? (run-either (list "/bin/kill" "-0" (number->string pid)) :stderr 'capture)
                    ) ;either-left?
                  ) ;gone?
                 ) ;
              (if (or gone? (zero? left))
                (check-true gone?)
                (begin
                  (sleep 0.01)
                  (loop (- left 1))
                ) ;begin
              ) ;if
            ) ;let
          ) ;let
        ) ;let*
      ) ;lambda
      (lambda ()
        (pi-abort-reset!)
        (when (file-exists? pid-file)
          (delete-file pid-file)
        ) ;when
      ) ;lambda
    ) ;dynamic-wind
  ) ;let*
) ;unless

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
