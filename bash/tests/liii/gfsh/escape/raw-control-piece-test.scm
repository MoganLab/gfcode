;; raw-control-piece
;; 源文本原生控制字符的读词保护。
;;
;; 语法
;; ----
;; (raw-control-piece text p)
;;
;; 参数
;; ----
;; text : string?
;; 源文本。
;; p : integer?
;; 当前读词下标（0 <= p < (string-length text)）。
;;
;; 返回值
;; -----
;; string?
;; 下标处是 U+0001/U+0002（与哨兵同形的原生控制字符）时返回
;; 「反斜杠 + 哨兵」的转义保护串，避免与 lexer 哨兵混淆；
;; 其余字符返回原样单字符串。

(import (scheme base) (liii check) (liii gfsh escape))

(check-set-mode! 'report-failed)

(check (raw-control-piece "abc" 1) => "b")
(check (raw-control-piece "$x" 0) => "$")
(check (raw-control-piece (string #\x0001) 0)
  =>
  (string-append "\\" escaped-dollar)
) ;check
(check (raw-control-piece (string #\x0002) 0)
  =>
  (string-append "\\" escaped-tilde)
) ;check

(check-report)
