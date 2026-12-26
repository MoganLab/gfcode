;; escape-literal
;; 反斜杠转义产生的字符 → 词文本片段。
;; $、~ 与 * ? [ ] 使用内部哨兵，保留字面来源直至 AST 归一化。
;;
;; 语法
;; ----
;; (escape-literal c)
;;
;; 参数
;; ----
;; c : char?
;; 反斜杠后一字符（已确定被转义）。
;;
;; 返回值
;; -----
;; string?
;; $ → 哨兵 U+0001，~ → 哨兵 U+0002，glob 元字符 → U+0003..U+0006；
;; 其余字符原样单字符串。

(import (scheme base) (liii check) (liii gfsh escape))

(check-set-mode! 'report-failed)

(check (escape-literal #\$) => escaped-dollar)
(check (escape-literal #\~) => escaped-tilde)
(check (escape-literal #\;) => ";")
(check (escape-literal #\{) => "{")
(check (escape-literal #\\) => "\\")
(check (escape-literal #\space) => " ")
(check (escape-literal #\*) => (string #\x0003))
(check (escape-literal #\?) => (string #\x0004))
(check (escape-literal #\[) => (string #\x0005))
(check (escape-literal #\]) => (string #\x0006))

(check-report)
