;; parts-prefix?
;; 按路径分量逐段比较：前缀向量是否为目标向量的前缀段。
;;
;; 语法
;; ----
;; (parts-prefix? prefix-parts target-parts) -> boolean
;;
;; 参数
;; ----
;; prefix-parts : vector
;; 前缀路径的分量向量（由 path-parts 产生）。
;;
;; target-parts : vector
;; 目标路径的分量向量。
;;
;; 返回值
;; ----
;; boolean
;; 前缀逐段等于目标对应段（Windows 下大小写不敏感）且不超出目标长度时 #t；
;; 任一段不等、前缀比目标长则为 #f。空前缀恒为 #t。

(import (scheme base) (liii check) (gfcode guard path-match))
(check-set-mode! 'report-failed)

;; 前缀是目标的前缀段：命中。
(check (parts-prefix? #("a" "b") #("a" "b" "c")) => #t)
(check (parts-prefix? #("a" "b") #("a" "b")) => #t)

;; 前缀比目标长：不命中。
(check (parts-prefix? #("a" "b" "c") #("a" "b")) => #f)

;; 中途某段不等：不命中。
(check (parts-prefix? #("a" "x") #("a" "b" "c")) => #f)
(check (parts-prefix? #("a") #("b")) => #f)

;; 空前缀恒为前缀。
(check (parts-prefix? #() #("a")) => #t)
(check (parts-prefix? #() #()) => #t)

;; 与 path-parts 组合：真实路径分量的前缀判定。
(check (parts-prefix? (vector "C:\\" "a") (vector "C:\\" "a" "b")) => #t)
(check (parts-prefix? (vector "C:\\" "x") (vector "C:\\" "a" "b")) => #f)

(check-report)
