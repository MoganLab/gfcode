;; plan-command-arg-error?
;; 判断 parse-plan-command-args 返回的 error 是否为非空参数错误说明。
;;
;; 语法
;; ----
;; (plan-command-arg-error? error)
;;
;; 参数
;; ----
;; error : any
;; parse-plan-command-args 返回值中的第 4 个值。
;;
;; 返回值
;; ------
;; boolean?
;; error 为非空字符串时返回 #t，为 #f、空串或其他类型时返回 #f。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (gfcode app interactive plan-args)
) ;import
(check-set-mode! 'report-failed)

(check (plan-command-arg-error? "Unknown /plan argument: x") => #t)
(check (plan-command-arg-error? #f) => #f)
(check (plan-command-arg-error? "") => #f)
(check (plan-command-arg-error? 'not-a-string) => #f)

(check-report)
