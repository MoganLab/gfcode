;; pi-async-bash-proc
;; 读取异步 bash 作业持有的底层 process。
;;
;; 语法
;; ----
;; (pi-async-bash-proc job)
;;
;; 参数
;; ----
;; job : async-bash?。
;;
;; 返回值
;; ----
;; process?，与启动时创建的进程对象一致。

(import (scheme base)
  (liii check)
  (liii os)
  (liii subprocess)
  (liii pi code core tools async-bash)
) ;import
(check-set-mode! 'report-failed)
(let ((job (pi-async-bash-start '(("command" . "echo proc")) 10 (getcwd) #f)))
  (check-true (process? (pi-async-bash-proc job)))
  (pi-async-bash-close! job)
) ;let

(check-report)
