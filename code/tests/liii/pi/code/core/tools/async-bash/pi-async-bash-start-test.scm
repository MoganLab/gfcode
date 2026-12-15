;; pi-async-bash-start
;; 校验 bash 参数并异步启动真实子进程。
;;
;; 语法
;; ----
;; (pi-async-bash-start args default-timeout cwd gfsh?)
;;
;; 参数
;; ----
;; args : list?；default-timeout : number?；cwd : string?；gfsh? : boolean?。
;;
;; 返回值
;; ----
;; async-bash 记录；gfsh 解析失败返回 (immediate error-text)。

(import (scheme base)
  (liii check)
  (liii os)
  (liii subprocess)
  (liii pi code core tools async-bash)
) ;import
(check-set-mode! 'report-failed)
(let ((job (pi-async-bash-start '(("command" . "echo ok")) 10 (getcwd) #f)))
  (check-true (process? (pi-async-bash-proc job)))
  (pi-async-bash-close! job)
) ;let
(let ((job (pi-async-bash-start '(("command" . "for")) 10 (getcwd) #t)))
  (check (car job) => 'immediate)
) ;let

(check-report)
