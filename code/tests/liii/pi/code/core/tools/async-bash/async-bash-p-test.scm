;; async-bash?
;; 判断对象是否为异步 bash 作业记录。
;;
;; 语法
;; ----
;; (async-bash? obj)
;;
;; 参数
;; ----
;; obj : 任意对象。
;;
;; 返回值
;; ----
;; boolean?；start 成功返回的记录为 #t，immediate 结果（普通
;; list）与其他对象为 #f。

(import (scheme base)
  (liii check)
  (liii os)
  (liii pi code core tools async-bash)
) ;import
(check-set-mode! 'report-failed)

(let ((job (pi-async-bash-start '(("command" . "echo pred")) 10 (getcwd) #f)))
  (check-true (async-bash? job))
  (pi-async-bash-close! job)
) ;let

(check-false (async-bash? (list 'immediate "some error")))
(check-false (async-bash? #f))
(check-false (async-bash? "job"))

(check-report)
