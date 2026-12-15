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
;; 未指定；清理后进程不再存活。

(import (scheme base)
  (liii check)
  (liii os)
  (liii subprocess)
  (liii pi code core tools async-bash)
) ;import
(check-set-mode! 'report-failed)
(let ((job (pi-async-bash-start '(("command" . "sleep 10")) 20 (getcwd) #f)))
  (pi-async-bash-close! job)
  (check-false (process-alive? (pi-async-bash-proc job)))
  (pi-async-bash-close! job)
) ;let

(check-report)
