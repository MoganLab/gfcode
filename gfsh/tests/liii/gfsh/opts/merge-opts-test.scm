;; merge-opts
;; opts plist 按键覆盖合并（base 优先，fallback 补缺），保持 base 顺序。
;;
;; 语法
;; ----
;; (merge-opts base fallback)
;;
;; 参数
;; ----
;; base : list?
;; 优先的 opts plist（bash 里靠后写、外层的重定向）。
;; fallback : list?
;; 补缺的 opts plist（内层、缺省值）。
;;
;; 返回值
;; -----
;; 合并后的 opts plist：base 的 key 全部保留，fallback 中 base 未声明的 key
;; 追加在末尾（保持 base 顺序）。

(import (scheme base) (liii check) (liii gfsh opts))

(check-set-mode! 'report-failed)

;; base 优先，fallback 补缺
(check (merge-opts '(:stdout "o") '(:stdout "x" :stderr "e"))
  =>
  '(:stdout "o" :stderr "e")
) ;check

;; base 与 fallback 无重叠：全部追加
(check (merge-opts '(:stdout "o") '(:stderr "e")) => '(:stdout "o" :stderr "e"))

;; base 为空：返回 fallback（逐对追加）
(check (merge-opts '() '(:stderr "e")) => '(:stderr "e"))

;; fallback 为空：返回 base
(check (merge-opts '(:stdout "o") '()) => '(:stdout "o"))

;; 都为空
(check (merge-opts '() '()) => '())

;; 参数个数错误
(check-catch 'wrong-number-of-args (merge-opts '()))
(check-catch 'wrong-number-of-args (merge-opts '(:stdout "o") '() #f))

(check-report)
