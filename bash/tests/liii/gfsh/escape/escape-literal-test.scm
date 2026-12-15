;; escape-literal
;; 反斜杠转义产生的字符 → 词文本片段。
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
;; $ → 哨兵 U+0001，~ → 哨兵 U+0002（保护其不被展开层
;; 当作变量/波浪号引用）；其余字符原样单字符串。

(import (scheme base) (liii check) (liii gfsh escape))

(check-set-mode! 'report-failed)

(check (escape-literal #\$) => escaped-dollar)
(check (escape-literal #\~) => escaped-tilde)
(check (escape-literal #\;) => ";")
(check (escape-literal #\{) => "{")
(check (escape-literal #\\) => "\\")
(check (escape-literal #\space) => " ")

(check-report)
