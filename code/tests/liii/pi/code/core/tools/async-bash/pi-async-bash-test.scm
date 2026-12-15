;; pi-async-bash 的真实子进程轮询与清理
;;
;; 语法
;; ----
;; (pi-async-bash-start args default-timeout cwd gfsh?)
;; (pi-async-bash-poll job on-update)
;; (pi-async-bash-close! job)
;;
;; 参数
;; ----
;; args : list?，bash 工具参数。
;; default-timeout : number?，默认超时秒数。
;; cwd : string?，工作目录；gfsh? : boolean?。
;; job : async-bash?，start 返回的进程记录。
;; on-update : procedure? 或 #f，累计输出回调。
;;
;; 返回值
;; ----
;; start 返回 job，解析失败返回 (immediate error-text)；poll 返回
;; 'running 或 (done text is-error? clean-text)；close 清理进程资源。

(import (scheme base)
  (scheme time)
  (liii check)
  (liii time)
  (liii os)
  (liii go)
  (liii pi ai abort)
  (liii pi code core tools async-bash)
) ;import

(check-set-mode! 'report-failed)

(define (drain job)
  (let loop
    ()
    (let ((result (pi-async-bash-poll job #f)))
      (if (eq? result 'running) (begin (pi-abort-wait 0.01) (loop)) result)
    ) ;let
  ) ;let
) ;define

(let ((job (pi-async-bash-start '(("command" . "echo async-ok")) 10 (getcwd) #f)))
  (let ((result (drain job)))
    (check (car result) => 'done)
    (check (cadr result) => "async-ok\n")
    (check (caddr result) => #f)
  ) ;let
  (pi-async-bash-close! job)
) ;let

(let ((job (pi-async-bash-start '(("command" . "sleep 20")) 60 (getcwd) #f))
      (ch (make-chan 1))
      (started (current-jiffy))
     ) ;
  (pi-abort-arm-chan! ch)
  (chan-send! ch 'abort 0)
  (let ((result (drain job)))
    (check (caddr result) => #t)
    (check (cadr result) => "Command aborted")
    (check-true
      (< (/ (- (current-jiffy) started) (jiffies-per-second)) 5)
    ) ;check-true
  ) ;let
  (pi-async-bash-close! job)
  (pi-abort-reset!)
) ;let

(check-report)
