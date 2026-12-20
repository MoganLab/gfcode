;; brand-green
;; `gf pi` Logo 的公共品牌绿色，以 RGB 列表形式导出。
;;
;; 语法
;; ----
;; brand-green
;;
;; 参数
;; ----
;; 无（RGB 列表常量绑定）。
;;
;; 返回值
;; ------
;; (listof integer?)，长度为 3 的 RGB 列表。
;;
;; 绿色表示启用、可用。

(import (scheme base) (liii check) (liii list) (gfcode app brand))

(check-set-mode! 'report-failed)

;; 1. 为长度为 3 的整数列表
(check (list? brand-green) => #t)
(check (length brand-green) => 3)

;; 2. 各分量为 0..255 的整数
(for-each
  (lambda (n) (check (integer? n) => #t) (check (and (>= n 0) (<= n 255)) => #t))
  brand-green
) ;for-each

;; 3. 数值与 Logo 绿色一致
(check brand-green => '(147 213 11))

(check-report)
