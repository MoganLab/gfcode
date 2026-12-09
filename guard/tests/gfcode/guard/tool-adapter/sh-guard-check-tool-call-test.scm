;; sh-guard-check-tool-call
;; 加载 cwd 的策略并返回 tool_call 监听器。
;;
;; 语法
;; ----
;; (sh-guard-check-tool-call cwd [builtin-path user-path project-path])
;;
;; 参数
;; ----
;; cwd : string?
;; 项目工作目录。
;;
;; opt-paths : string?
;; 可选的三层配置路径。
;;
;; 返回值
;; ----
;; procedure?
;; 非 bash 工具 continue，bash 工具按策略返回 continue 或 block。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!
(import (scheme base) (liii check) (gfcode guard tool-adapter))
(check-set-mode! 'report-failed)

(define listener (sh-guard-check-tool-call "."))
(check
  (listener '((tool . "read") (input (path . "README.md"))))
  =>
  'continue
) ;check

(check-report)
