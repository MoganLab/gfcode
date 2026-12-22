;; resolve-entry-against
;; 目录项写目标路径相对 cwd 规范化为绝对路径：解析父目录但保留最终项名，
;; 不跟随最终符号链接。供目录项变更（如 mv 源、touch -h 链接本身）在前缀
;; 匹配前按词法路径裁决，使指向工作区外的链接按目录项路径而非物理落点判定。
;;
;; 语法
;; ----
;; (resolve-entry-against raw base) -> path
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
;; 绝对规范路径，父目录经 path-resolve 物理解析，最终分量仅词法保留。

(import (scheme base) (liii check) (liii path) (gfcode guard path-match))
(check-set-mode! 'report-failed)

;; 绝对路径：父目录 resolve，最终项名保留。
(check (path->string (resolve-entry-against "/a/b" "/cwd"))
  =>
  (path->string (path-join (path-resolve (path "/a")) (path "b")))
) ;check

;; 相对路径：先相对 base 拼接，再父目录 resolve、保留最终项名。
(check (path->string (resolve-entry-against "x" "/cwd"))
  =>
  (path->string (path-join (path-resolve (path "/cwd")) (path "x")))
) ;check

;; "." 的最终项名为当前目录名：父目录为 base 的父，最终项名为 base 末段。
;; 与 resolve-against 不同：最终分量不被 path-resolve 折叠。
(check (path->string (resolve-entry-against "." "/cwd"))
  =>
  (path->string
    (path-join (path-resolve (path-parent (path "/cwd"))) (path "cwd"))
  ) ;path->string
) ;check

;; ".." 的最终分量是父目录本身，须折叠解析（如 find .. -delete 的删除起点），
;; 否则会残留 ".." 段而误判前缀。
(check (path->string (resolve-entry-against ".." "/ws/sub"))
  =>
  (path->string (path-resolve (path "/ws")))
) ;check

;; 返回值是 path 记录。
(check-true (path? (resolve-entry-against "/a/b" "/cwd")))

(check-report)
