;; word-has-active-glob?
;; 判断字面字符串是否含活动 glob 元字符（* ? 或有效 [...]）。
;;
;; 语法
;; ----
;; (word-has-active-glob? s) -> boolean?
;;
;; 参数
;; ----
;; s : string?
;; 字面字符串。
;;
;; 返回值
;; ------
;; 含 * ? 或有效 [...] 时返回 #t；残缺的 [、空类 [] 与空否定类 [!]
;; 按字面处理，返回 #f。初始 ] 是类成员，因此 []] 与 [!]] 为有效类。

(import (scheme base) (liii check) (liii gfsh glob))
(check-set-mode! 'report-failed)

(check-true (word-has-active-glob? "*"))
(check-true (word-has-active-glob? "a*.log"))
(check-true (word-has-active-glob? "?"))
(check-true (word-has-active-glob? "[abc]"))
(check-true (word-has-active-glob? "foo[xy].txt"))
(check-true (word-has-active-glob? "[]]"))
(check-true (word-has-active-glob? "[!]]"))
(check-false (word-has-active-glob? "[]"))
(check-false (word-has-active-glob? "[!]"))
(check-false (word-has-active-glob? "[!a"))
(check-false (word-has-active-glob? "foo"))
(check-false (word-has-active-glob? ""))
(check-false (word-has-active-glob? "[unfinished"))
(check-false (word-has-active-glob? "no-glob-here"))

(check-report)
