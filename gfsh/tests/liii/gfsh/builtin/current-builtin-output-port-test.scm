;; current-builtin-output-port
;; 复合命令重定向期间共享的内建命令输出端口参数。
;;
;; 语法
;; ----
;; (current-builtin-output-port)
;; (current-builtin-output-port port)
;;
;; 参数
;; ----
;; port : output-port? 或 #f
;; parameterize 绑定的共享输出端口；未绑定时为 #f。
;;
;; 返回值
;; -----
;; output-port? 或 #f
;; 当前动态作用域中的共享输出端口。

(import (scheme base) (liii check) (liii gfsh builtin))

(check-set-mode! 'report-failed)

(check (current-builtin-output-port) => #f)
(let ((port (open-output-string)))
  (parameterize ((current-builtin-output-port port))
    (check (current-builtin-output-port) => port)
  ) ;parameterize
  (close-output-port port)
) ;let
(check (current-builtin-output-port) => #f)

(check-report)
