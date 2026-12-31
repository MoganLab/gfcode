;; sh-glob-pattern
;; 取 sh-glob 节点内的模式字符串。
;;
;; 语法
;; ----
;; (sh-glob-pattern node) -> string?
;;
;; 参数
;; ----
;; node : pair?
;; sh-glob 节点。
;;
;; 返回值
;; ------
;; 节点内的活动 glob 模式字符串。

(import (scheme base) (liii check) (liii gfsh glob))
(check-set-mode! 'report-failed)

(check (sh-glob-pattern '(sh-glob "*.log")) => "*.log")
(check (sh-glob-pattern '(sh-glob "[abc].scm")) => "[abc].scm")
(check (sh-glob-pattern (sh-glob "a?.txt")) => "a?.txt")

(check-report)
