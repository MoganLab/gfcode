;; pi-run-command-chunks
;; 通过真实 gfsh 工具调用验证跨进程组的取消。
;;
;; 语法
;; ----
;; (pi-run-command-chunks argv cwd timeout on-chunk abort?)
;;
;; 参数
;; ----
;; argv、工作目录、超时、输出回调与中止谓词。
;;
;; 返回值
;; ----
;; 退出码；中止时为 aborted，工具据此报告 Command aborted。

(import (scheme base)
  (scheme file)
  (scheme time)
  (liii time)
  (liii check)
  (liii os)
  (liii path)
  (liii subprocess)
  (liii either)
  (liii uuid)
  (liii string)
  (liii pi code core tools bash)
) ;import
(check-set-mode! 'report-failed)
;; gfsh 为外部命令另建进程组；必须连同其中的 sleep 一起停止。
(unless (os-windows?)
  (let* ((pid-file (path->string (path-join (path-temp-dir) (uuid4))))
         (cmd (string-append "sh -c 'sleep 5 & echo $$ $! > \"" pid-file "\"; wait'"))
         (ready?
           (lambda ()
             (and (file-exists? pid-file)
               (call-with-input-file pid-file (lambda (p) (number? (read p))))
             ) ;and
           ) ;lambda
         ) ;ready?
         (t0 (current-jiffy))
        ) ;
    (let-values (((out err?)
                  (pi-execute-bash (list (cons "command" cmd)) :gfsh? #t :check-abort ready?)
                 ) ;
                ) ;
      (check err? => #t)
      (check-true (string-contains? out "Command aborted"))
      (check-true
        (< (/ (- (current-jiffy) t0) (jiffies-per-second)) 3)
      ) ;check-true
    ) ;let-values
    (let ((pids
            (call-with-input-file pid-file (lambda (port) (list (read port) (read port))))
          ) ;pids
         ) ;
      (delete-file pid-file)
      (sleep 0.1)
      (for-each
        (lambda (pid)
          (check-true
            (either-left? (run-either (list "/bin/kill" "-0" (number->string pid)) :stderr 'capture)
            ) ;either-left?
          ) ;check-true
        ) ;lambda
        pids
      ) ;for-each
    ) ;let
  ) ;let*
) ;unless

(check-report)
