;; sh-glob
;; 构造 (sh-glob <pattern>) 活动模式节点。
;;
;; 语法
;; ----
;; (sh-glob pattern) -> pair?
;;
;; 参数
;; ----
;; pattern : string?
;; 活动 glob 模式文本。
;;
;; 返回值
;; ------
;; (sh-glob <pattern>) 节点。

(import (scheme base) (liii check) (liii gfsh glob))
(check-set-mode! 'report-failed)

(check (sh-glob "*.log") => '(sh-glob "*.log"))
(check (sh-glob "a?.txt") => '(sh-glob "a?.txt"))
(check (sh-glob "[abc].scm") => '(sh-glob "[abc].scm"))

(check-report)
