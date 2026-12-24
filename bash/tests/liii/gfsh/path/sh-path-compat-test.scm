;; sh-path 节点在 stem formatter 中的兼容性：还原为原始路径文本，
;; 含空格时按需引号，不做平台替换。
;;
;; 语法
;; ----
;; (sh-stem->bash node) -> string
;;
;; 参数
;; ----
;; node : list?，含 sh-path 节点的 sh-stem AST。
;;
;; 返回值
;; ------
;; 含 sh-path 节点的 AST 逆向生成的 bash 文本与等价字符串参数一致。

(import (scheme base) (liii check) (liii gfsh))
(check-set-mode! 'report-failed)

;; sh-path 还原为原始路径文本（不含元字符时无需引号）。
(check (sh-stem->bash '(cat (sh-path "/tmp/a.txt"))) => "cat /tmp/a.txt")
(check (sh-stem->bash '(cat (sh-path "/d/project"))) => "cat /d/project")
(check (sh-stem->bash '(cat (sh-path "C:/Users/x"))) => "cat C:/Users/x")
;; 含空格的路径仍需引号。
(check (sh-stem->bash '(cat (sh-path "/tmp/a b.txt")))
  =>
  "cat \"/tmp/a b.txt\""
) ;check
;; 重定向目标为 sh-path 时同样还原原始路径。
(check (sh-stem->bash '(sh-out (sh-path "/tmp/a.txt") (echo "hi")))
  =>
  "echo hi > /tmp/a.txt"
) ;check

(check-report)
