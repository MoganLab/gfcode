;; pi-async-bash-close!
;; 终止存活命令并释放进程资源，重复清理不抛异常。
;;
;; 语法
;; ----
;; (pi-async-bash-close! job)
;;
;; 参数
;; ----
;; job : async-bash?。
;;
;; 返回值
;; ----
;; 未指定；清理后进程不再存活。清理统一委托
;; process-kill-tree :timeout 0（无优雅期），POSIX 上 gfsh 多层
;; 派生的子孙进程也被清空，清理耗时有界。

(import (scheme base)
  (scheme time)
  (liii time)
  (liii check)
  (liii os)
  (liii string)
  (liii either)
  (liii subprocess)
  (liii pi code core tools async-bash)
) ;import
(check-set-mode! 'report-failed)
(let ((job (pi-async-bash-start '(("command" . "sleep 10")) 20 (getcwd) #f)))
  (pi-async-bash-close! job)
  (check-false (process-alive? (pi-async-bash-proc job)))
  (pi-async-bash-close! job)
) ;let

;; POSIX + gfsh：gf 解释器 → shell → sleep 多层派生，清理靠
;; process-kill-tree 的进程组广播即可清空，且耗时应有界（< 2s）。
(when (not (os-windows?))
  (let ((job (pi-async-bash-start '(("command" . "sh -c 'sleep 30'")) 30 (getcwd) #t)))
    (when (async-bash? job)
      (let ((pid (process-pid (pi-async-bash-proc job))))
        ;; 等子孙进程派生完成。
        (sleep 0.3)
        (let ((started (current-jiffy)))
          (pi-async-bash-close! job)
          (check-true
            (< (/ (- (current-jiffy) started) (jiffies-per-second)) 2)
          ) ;check-true
        ) ;let
        (check-false (process-alive? (pi-async-bash-proc job)))
        (let ((res (run-either (list "pgrep" "-P" (number->string pid)) :stdout 'capture)))
          (check-true
            (string-null? (if (either-right? res) (to-right res) (process-error-stdout (to-left res)))
            ) ;string-null?
          ) ;check-true
        ) ;let
      ) ;let
    ) ;when
  ) ;let
) ;when

(check-report)
