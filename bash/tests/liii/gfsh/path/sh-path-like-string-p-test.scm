;; sh-path-like-string?
;; 判断字符串是否具有明显的路径形态，用于 parser 标记 sh-path。
;;
;; 语法
;; ----
;; (sh-path-like-string? s) -> boolean?
;;
;; 参数
;; ----
;; s : any?
;; 待判定的值。
;;
;; 返回值
;; ------
;; 覆盖 POSIX 绝对路径、MSYS 单字母盘符、Windows 原生绝对路径、./ ../；
;; 普通文件名、URL、命令选项、多段相对路径返回 #f。

(import (scheme base)
  (liii check)
  (liii gfsh path)
) ;import
(check-set-mode! 'report-failed)

;; 明显路径形态。
(check-true (sh-path-like-string? "/tmp/a.txt"))
(check-true (sh-path-like-string? "/tmp"))
(check-true (sh-path-like-string? "/c/Users/darcy"))
(check-true (sh-path-like-string? "/d/project"))
(check-true (sh-path-like-string? "/usr/bin"))
(check-true (sh-path-like-string? "/a"))
(check-true (sh-path-like-string? "C:/Users/darcy"))
(check-true (sh-path-like-string? "C:\\Users\\darcy"))
(check-true (sh-path-like-string? "./test.scm"))
(check-true (sh-path-like-string? "../README.md"))
(check-true (sh-path-like-string? "/dev/null"))

;; 非明显路径。
(check-false (sh-path-like-string? "README.md"))
(check-false (sh-path-like-string? "test.scm"))
(check-false (sh-path-like-string? "foo/bar"))
(check-false (sh-path-like-string? "https://example.com/a"))
(check-false (sh-path-like-string? "--dry-run"))
(check-false (sh-path-like-string? "-r"))
(check-false (sh-path-like-string? ""))
(check-false (sh-path-like-string? 123))

(check-report)
