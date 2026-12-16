;; pi-async-bash-poll
;; 非阻塞读取子进程输出并落定完成、abort 或超时结果。
;;
;; 语法
;; ----
;; (pi-async-bash-poll job on-update)
;;
;; 参数
;; ----
;; job : async-bash?；on-update : procedure? 或 #f。
;;
;; 返回值
;; ----
;; 'running，或 (done text is-error? clean-text)。

(import (scheme base)
  (scheme time)
  (liii check)
  (liii os)
  (liii string)
  (liii time)
  (liii subprocess)
  (liii go)
  (liii pi ai abort)
  (liii pi code core tools async-bash)
) ;import
(check-set-mode! 'report-failed)
(let ((job (pi-async-bash-start '(("command" . "echo poll-ok")) 10 (getcwd) #f)))
  (let loop
    ()
    (let ((result (pi-async-bash-poll job #f)))
      (if (eq? result 'running)
        (begin
          (sleep 0.01)
          (loop)
        ) ;begin
        (begin
          (check (car result) => 'done)
          (check (cadr result) => "poll-ok\n")
        ) ;begin
      ) ;if
    ) ;let
  ) ;let
  (pi-async-bash-close! job)
) ;let

;; 持续输出不能让读取循环饿死 deadline 检查。
(let* ((job
         (pi-async-bash-start '(("command" . "while true; do printf output; done"))
           0.1
           (getcwd)
           #f
         ) ;pi-async-bash-start
       ) ;job
       (started (current-jiffy))
      ) ;
  (sleep 0.15)
  (let ((result (pi-async-bash-poll job #f)))
    (check (car result) => 'done)
    (check-true (string-contains? (cadr result) "Command timed out"))
    (check-true (< (/ (- (current-jiffy) started) (jiffies-per-second)) 3))
  ) ;let
  (pi-async-bash-close! job)
) ;let*

;; 已退出的命令即使在 poll 时 abort 已被 arm，也应报告真实退出码，
;; 而非被误判为中止（回归：process-poll 先取退出码再判 abort/deadline）。
(let* ((ch (make-chan 1))
       (job (pi-async-bash-start '(("command" . "echo done-then-abort"))
             10
             (getcwd)
             #f
           ) ;pi-async-bash-start
       ) ;job
      ) ;
  ;; 等命令真正退出后再 arm abort 并 poll。
  (let loop
    ()
    (when (eq? (process-poll (pi-async-bash-proc job)) #f)
      (sleep 0.01)
      (loop)
    ) ;when
  ) ;let
  (pi-abort-arm-chan! ch)
  (chan-send! ch 'abort 0)
  (let ((result (pi-async-bash-poll job #f)))
    (check (car result) => 'done)
    (check (cadr result) => "done-then-abort\n")
    (check (caddr result) => #f)
  ) ;let
  (pi-async-bash-close! job)
  (pi-abort-reset!)
) ;let*

(check-report)
