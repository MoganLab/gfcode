;; flat-line-list
;; 把“单个字符串或字符串列表”展平为一维行列表：字符串算一行，列表原样保留。
;;
;; 语法
;; ----
;; (flat-line-list items)
;;
;; 参数
;; ----
;; items : list，元素为字符串或字符串列表。
;;
;; 返回值
;; ----
;; list 一维行列表。

(import (scheme base)
  (liii check)
  (liii list)
  (gfcode app interactive widget-render)
) ;import
(check-set-mode! 'report-failed)

(check (flat-line-list '()) => '())
(check (flat-line-list '("a" "b")) => '("a" "b"))
(check (flat-line-list '(("a" "b") "c")) => '("a" "b" "c"))
(check (flat-line-list '(("a") ("b" "c"))) => '("a" "b" "c"))

(check-report)
