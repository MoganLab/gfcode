;; opts-ref
;; 查询 opts plist 中某 key 的值。
;;
;; 语法
;; ----
;; (opts-ref opts key)
;;
;; 参数
;; ----
;; opts : list?
;; opts plist（key 与 value 交替的偶数长度关联表）。
;; key : symbol?
;; 要查询的键。
;;
;; 返回值
;; -----
;; 声明该 key 时返回对应 value；未声明或 plist 不含该 key 时返回 #f。

(import (scheme base) (liii check) (liii gfsh opts))

(check-set-mode! 'report-failed)

;; 声明的 key 返回对应值
(check (opts-ref '(:stdout "f" :stderr "e") :stdout) => "f")
(check (opts-ref '(:stdout "f" :stderr "e") :stderr) => "e")

;; 未声明的 key 返回 #f
(check (opts-ref '(:stdout "f") :stderr) => #f)

;; 空 plist 返回 #f
(check (opts-ref '() :stdout) => #f)

;; 取首个匹配的 key（同名 key 取首个 value）
(check (opts-ref '(:stdout "a" :stdout "b") :stdout) => "a")

;; 参数个数错误
(check-catch 'wrong-number-of-args (opts-ref '()))
(check-catch 'wrong-number-of-args (opts-ref '(:stdout "f") :stdout #f))

(check-report)
