;; sh-glob 节点构造与判定。
;;
;; 语法
;; ----
;; (sh-glob pattern) -> pair?
;; (sh-glob? node) -> boolean?
;; (sh-glob-pattern node) -> string?
;; (word-has-active-glob? s) -> boolean?
;;
;; 参数
;; ----
;; pattern : string?
;; 活动 glob 模式文本。
;; node : any?
;; 待判定的 AST 节点或值。
;; s : string?
;; 字面字符串。
;;
;; 返回值
;; ------
;; sh-glob 构造 (sh-glob <pattern>)；sh-glob? 仅对该形式返回 #t；
;; word-has-active-glob? 仅在含 * ? 或有效 [...] 时返回 #t，
;; 残缺的 [（无匹配 ]）返回 #f。

(import (scheme base) (liii check) (liii gfsh glob))
(check-set-mode! 'report-failed)

(check (sh-glob "*.log") => '(sh-glob "*.log"))
(check-true (sh-glob? '(sh-glob "*.log")))
(check-true (sh-glob? (sh-glob "a?.txt")))
(check-false (sh-glob? "*.log"))
(check-false (sh-glob? '(sh-path "*.log")))
(check-false (sh-glob? '(sh-concat "*" "x")))
(check-false (sh-glob? '(sh-glob)))
(check-false (sh-glob? '(sh-glob 123)))
(check (sh-glob-pattern '(sh-glob "[abc].scm")) => "[abc].scm")

(check-true (word-has-active-glob? "*"))
(check-true (word-has-active-glob? "a*.log"))
(check-true (word-has-active-glob? "?"))
(check-true (word-has-active-glob? "[abc]"))
(check-true (word-has-active-glob? "foo[xy].txt"))
(check-false (word-has-active-glob? "foo"))
(check-false (word-has-active-glob? ""))
(check-false (word-has-active-glob? "[unfinished"))
(check-false (word-has-active-glob? "no-glob-here"))

(check-report)
