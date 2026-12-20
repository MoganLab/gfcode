;; brand-red
;; `gf pi` Logo 的公共品牌红色，以 RGB 列表形式导出。
;;
;; 语法
;; ----
;; brand-red
;;
;; 参数
;; ----
;; 无（RGB 列表常量绑定）。
;;
;; 返回值
;; ------
;; (listof integer?)，长度为 3 的 RGB 列表。
;;
;; 红色表示停用、不可用。

(import (scheme base) (liii check) (liii list) (gfcode app brand))

(check-set-mode! 'report-failed)

;; 1. 为长度为 3 的整数列表
(check (list? brand-red) => #t)
(check (length brand-red) => 3)

;; 2. 各分量为 0..255 的整数
(for-each
  (lambda (n) (check (integer? n) => #t) (check (and (>= n 0) (<= n 255)) => #t))
  brand-red
) ;for-each

;; 3. 数值与 Logo 红色一致
(check brand-red => '(250 66 56))

(check-report)
