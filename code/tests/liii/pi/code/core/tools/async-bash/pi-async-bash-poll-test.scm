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

(check-report)
