;; pi-bash-format-result
;; 将清理后的输出和进程退出码格式化为 bash 工具结果。
;;
;; 语法
;; ----
;; (pi-bash-format-result clean-text exit-code timeout is-gfsh?)
;; (pi-bash-format-result clean-text exit-code timeout is-gfsh? total-lines)
;;
;; 参数
;; ----
;; clean-text : string?，已清理的输出。
;; exit-code : integer?，0 成功，-1 超时，-2 abort，其余为退出码。
;; timeout : number?；is-gfsh? : boolean?。
;; total-lines : integer?，可选，滚动尾窗前的完整输出总行数。
;;
;; 返回值
;; ----
;; (values text is-error?)。退出码 0 返回清理输出；失败时保留输出并附
;; 超时、abort 或退出码说明，gfsh 使用对应错误前缀。

(import (scheme base) (liii check) (liii string) (liii pi code core tools bash))
(check-set-mode! 'report-failed)

(let-values (((text error?) (pi-bash-format-result "ok\n" 0 10 #f)))
  (check text => "ok\n")
  (check error? => #f)
) ;let-values

(let-values (((text error?) (pi-bash-format-result "partial" -2 10 #f)))
  (check-true (string-contains? text "partial"))
  (check-true (string-contains? text "Command aborted"))
  (check error? => #t)
) ;let-values

(let-values (((text error?) (pi-bash-format-result "" -1 3 #t)))
  (check text => "gfsh execution error: Command timed out after 3 seconds")
  (check error? => #t)
) ;let-values

(let-values (((text error?) (pi-bash-format-result "tail-1\ntail-2\ntail-3" 0 10 #f 15000)))
  (check-true (string-contains? text "Showing lines 14998-15000 of 15000"))
  (check error? => #f)
) ;let-values

(check-report)
