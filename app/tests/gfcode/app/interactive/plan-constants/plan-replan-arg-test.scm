;; plan-replan-arg / plan-md-path?
;; 执行回看“暂停”后，前台以该哨兵作为 /plan 正文提交，plan-mode lifecycle
;; 据此识别重新规划意图。值固定为 "__plan-mode:replan__"。
;; plan-md-path? 为前台与 plan-mode 消费者共享的 --path 校验器：
;; 参数为非空字符串且去两端空白后以 .md 结尾（且文件名部分非空）。
;;
;; 语法
;; ----
;; plan-replan-arg
;; (plan-md-path? raw)
;;
;; 参数
;; ----
;; raw : any（plan-md-path?），待校验的路径字符串。
;;
;; 返回值
;; ----
;; plan-replan-arg 为固定哨兵字符串 "__plan-mode:replan__"；
;; plan-md-path? 返回布尔值 #t 或 #f。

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
(check-true (plan-md-path? "docs/a.md"))
(check-true (plan-md-path? "  docs/a.md  "))
(check-false (plan-md-path? "notes.txt"))
(check-false (plan-md-path? "foo.md.txt"))
(check-false (plan-md-path? ".md"))
(check-false (plan-md-path? ""))
(check-false (plan-md-path? "   "))
(check-false (plan-md-path? #f))

(check-report)
