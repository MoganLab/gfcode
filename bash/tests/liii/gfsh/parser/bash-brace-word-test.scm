;; bash->sh-stem
;; 词首花括号字面词的解析：bash 中 { 是保留字而非元字符，仅在
;; 词首且后跟空白/分隔符时才构成命令分组；{} / {a,b} 等是普通词。
;;
;; 语法
;; ----
;; (bash->sh-stem text)
;;
;; 参数
;; ----
;; text : string?
;; 含词首花括号字面词（如 find -exec 的 {}）的 bash 命令行源码字符串。
;;
;; 返回值
;; -----
;; pair?
;; {} / {}.bak / {a,b} 等原样保留为字符串参数，不报解析错误、
;; 不被误认为命令分组；gfsh 不做花括号展开，{a,b} 原样保留。

(import (scheme base) (liii check) (liii gfsh parser))

(check-set-mode! 'report-failed)

;; find -exec 的 {} 占位符：作为普通参数原样保留，不报解析错误
(check (bash->sh-stem "find . -name '*.tmp' -exec rm {} ';'")
  =>
  '(find "." "-name" "*.tmp" "-exec" "rm" "{}" ";")
) ;check
(check (bash->sh-stem "find . -name '*.log' -exec grep -n TODO {} +")
  =>
  '(find "." "-name" "*.log" "-exec" "grep" "-n" "TODO" "{}" "+")
) ;check
;; {} 可在参数中多次出现（-exec 的 mv {} {}.bak 用法）
(check (bash->sh-stem "find . -exec mv {} {}.bak ';'")
  =>
  '(find "." "-exec" "mv" "{}" "{}.bak" ";")
) ;check
;; {a,b} 花括号展开式也是普通词（gfsh 不做展开，原样保留）
(check (bash->sh-stem "echo {a,b}") => '(echo "{a,b}"))
;; {} 在命令名位置同样是字面词，不构成分组
(check (bash->sh-stem "{} arg") => '({} "arg"))

;; 未加引号的 \; 终结符：词法剥离反斜杠后是字面参数 ";"，
;; 不再是命令分隔符，-print 等后续参数不会被拆成新命令
(check (bash->sh-stem "find . -name '*.tmp' -exec rm {} \\;")
  =>
  '(find "." "-name" "*.tmp" "-exec" "rm" "{}" ";")
) ;check
(check (bash->sh-stem "find . -exec echo {} \\; -print")
  =>
  '(find "." "-exec" "echo" "{}" ";" "-print")
) ;check
;; \{\} 转义剥离后同样是 find 占位符 "{}"
(check (bash->sh-stem "find . -exec echo \\{\\} \\;")
  =>
  '(find "." "-exec" "echo" "{}" ";")
) ;check

(check-report)
