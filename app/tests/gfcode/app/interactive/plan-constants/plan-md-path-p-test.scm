;; plan-md-path?
;; 校验 \/plan --path 的路径参数：去两端空白后非空、以 .md 结尾且文件名非空。
;; 前台 app-submit 与 plan-mode lifecycle 共用该校验规则。
;;
;; 语法
;; ----
;; (plan-md-path? raw)
;;
;; 参数
;; ----
;; raw : any，待校验的路径值。
;;
;; 返回值
;; ----
;; boolean?
;; 合法 .md 路径返回 #t，否则返回 #f。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base) (liii check) (gfcode app interactive plan-constants))
(check-set-mode! 'report-failed)

(check-true (plan-md-path? "plan.md"))
(check-true (plan-md-path? "docs/plan.md"))
(check-true (plan-md-path? "  docs/plan.md  "))
(check-false (plan-md-path? "notes.txt"))
(check-false (plan-md-path? "foo.md.txt"))
(check-false (plan-md-path? ".md"))
(check-false (plan-md-path? "plan.MD"))
(check-false (plan-md-path? ""))
(check-false (plan-md-path? "   "))
(check-false (plan-md-path? #f))

(check-report)
