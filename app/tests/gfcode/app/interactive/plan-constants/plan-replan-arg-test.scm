;; plan-replan-arg
;; 执行回看“暂停”后，前台以该哨兵作为 /plan 正文提交，plan-mode lifecycle
;; 据此识别重新规划意图。值固定为 "__plan-mode:replan__"。
;;
;; 语法
;; ----
;; plan-replan-arg
;;
;; 参数
;; ----
;; 无（字符串常量绑定）。
;;
;; 返回值
;; ----
;; string?
;; 固定哨兵字符串 "__plan-mode:replan__"。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii string)
  (gfcode app interactive plan-constants)
) ;import
(check-set-mode! 'report-failed)

(check-true (string? plan-replan-arg))
(check (string-length plan-replan-arg)
  =>
  (string-length "__plan-mode:replan__")
) ;check
(check (string=? plan-replan-arg "__plan-mode:replan__") => #t)

(check-report)
