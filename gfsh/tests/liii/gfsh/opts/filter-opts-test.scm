;; filter-opts
;; 取 opts plist 中指定 key 的子集（保持原顺序）。
;;
;; 语法
;; ----
;; (filter-opts opts keys)
;;
;; 参数
;; ----
;; opts : list?
;; opts plist。
;; keys : list?
;; 要保留的 key 列表（symbol）。
;;
;; 返回值
;; -----
;; 仅含 keys 中出现的 key/value 对的 opts plist，顺序与原 opts 一致。

(import (scheme base) (liii check) (liii gfsh opts))

(check-set-mode! 'report-failed)

;; 取子集保持原顺序
(check (filter-opts '(:stderr "e" :stdin "i" :stdout "o") '(:stdin :stderr))
  =>
  '(:stderr "e" :stdin "i")
) ;check

;; keys 不在 opts 中的项被忽略
(check (filter-opts '(:stdout "o") '(:stderr)) => '())

;; 空 opts 返回空
(check (filter-opts '() '(:stdout)) => '())

;; 空 keys 返回空
(check (filter-opts '(:stdout "o" :stderr "e") '()) => '())

;; 参数个数错误
(check-catch 'wrong-number-of-args (filter-opts '()))
(check-catch 'wrong-number-of-args (filter-opts '(:stdout "o") '(:stdout) #f))

(check-report)
