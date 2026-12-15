;; escaped-dollar
;; 转义 $ 的哨兵字符串（issue #242）。
;;
;; 语法
;; ----
;; escaped-dollar
;;
;; 参数
;; ----
;; 无（常量绑定）。
;;
;; 返回值
;; -----
;; string?
;; 单字符字符串 U+0001，标记词文本中「来自 \$ 转义的 $」。

(import (scheme base) (liii check) (liii gfsh escape))

(check-set-mode! 'report-failed)

(check escaped-dollar => (string #\x0001))
(check (string-length escaped-dollar) => 1)

(check-report)
