;; pi-bash-prepare
;; 串行与异步 bash 执行共用的参数校验、gfsh 安全检查和 argv 构造。
;;
;; 语法
;; ----
;; (pi-bash-prepare args default-timeout gfsh?)
;;
;; 参数
;; ----
;; args : list?，command 必填，timeout 可选。
;; default-timeout : number?，默认超时秒数。
;; gfsh? : boolean?，是否使用 gfsh。
;;
;; 返回值
;; ----
;; (values argv timeout immediate-error)。校验通过时 argv 为命令列表、
;; immediate-error 为 #f；gfsh 解析失败时 argv 为 #f 并返回错误文本。
;; 无效 command/timeout 抛错，与 pi-execute-bash 一致。
;; 注意：pi-execute-bash 的 :timed-out? #t 路径不执行命令，不再校验
;; command（直接返回超时文本）；command 校验统一由本函数承担。

(import (scheme base) (liii check) (liii string) (liii pi code core tools bash))
(check-set-mode! 'report-failed)

(let-values (((argv timeout error) (pi-bash-prepare '(("command" . "echo ok")) 10 #f)))
  (check-true (pair? argv))
  (check timeout => 10)
  (check error => #f)
) ;let-values

(let-values (((argv timeout error)
              (pi-bash-prepare '(("command" . "echo ok") ("timeout" . 2)) 10 #f)
             ) ;
            ) ;
  (check timeout => 2)
) ;let-values

(let-values (((argv timeout error) (pi-bash-prepare '(("command" . "for")) 10 #t)))
  (check argv => #f)
  (check-true (string-contains? error "gfsh parse error:"))
) ;let-values

(check-catch 'error (pi-bash-prepare '() 10 #f))
(check-catch 'error
  (pi-bash-prepare '(("command" . "echo") ("timeout" . 0)) 10 #f)
) ;check-catch

(check-report)
