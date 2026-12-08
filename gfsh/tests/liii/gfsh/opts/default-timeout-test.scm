;; default-timeout
;; 读取默认子进程超时（秒）。
;;
;; 语法
;; ----
;; (default-timeout)
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; -----
;; number?
;; GFSH_TIMEOUT 环境变量为有效数字时返回该值；否则返回缺省 3600。

(import (scheme base) (liii check) (liii os) (liii gfsh opts))

(check-set-mode! 'report-failed)

;; GFSH_TIMEOUT 未设置或非数字时返回缺省 3600
;; （依赖测试运行环境未设 GFSH_TIMEOUT；若已设为数字则按该值断言）
(let ((env (getenv "GFSH_TIMEOUT")))
  (if (and env (string->number env))
    (check (default-timeout) => (string->number env))
    (check (default-timeout) => 3600)
  ) ;if
) ;let

;; 返回值为 number?
(check-true (number? (default-timeout)))

;; 无参数：不接受额外参数
(check-catch 'wrong-number-of-args (default-timeout #f))

(check-report)
