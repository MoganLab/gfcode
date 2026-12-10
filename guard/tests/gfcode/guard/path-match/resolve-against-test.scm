;; resolve-against
;; 规则/写目标路径相对 cwd 规范化为绝对路径：先展开 ~，绝对路径直接 resolve，
;; 相对路径相对 base resolve。供前缀匹配前把两侧路径统一为绝对规范形式。
;;
;; 语法
;; ----
;; (resolve-against raw base) -> path
;;
;; 参数
;; ----
;; raw : string?
;; 原始路径，可能是相对、绝对或含 ~ 的路径。
;;
;; base : string?
;; 用于解析相对路径的基准目录（主 cwd）。
;;
;; 返回值
;; ----
;; path
;; 绝对规范路径。绝对/含 ~ 的 raw 直接 resolve；相对 raw 以 base 为前缀 resolve。

(import (scheme base) (liii check) (liii path) (gfcode guard path-match))
(check-set-mode! 'report-failed)

;; 绝对路径：直接 resolve（Windows 上 "/a/b" 解析到当前盘根 C:\a\b）。
(check (path->string (resolve-against "/a/b" "/cwd")) => "C:\\a\\b")
(check (path->string (resolve-against "/a/b" "/cwd"))
  =>
  (path->string (path-resolve (path "/a/b")))
) ;check

;; 相对路径：相对 base resolve。
(check (path->string (resolve-against "x" "/cwd")) => "C:\\cwd\\x")
(check (path->string (resolve-against "x" "/cwd"))
  =>
  (path->string (path-resolve (path-join (path "/cwd") (path "x"))))
) ;check

;; "." 解析为 base 自身。
(check (path->string (resolve-against "." "/cwd")) => "C:\\cwd")
(check (path->string (resolve-against "." "/cwd"))
  =>
  (path->string (path-resolve (path-join (path "/cwd") (path "."))))
) ;check

;; 返回值是 path 记录。
(check-true (path? (resolve-against "/a/b" "/cwd")))

(check-report)
