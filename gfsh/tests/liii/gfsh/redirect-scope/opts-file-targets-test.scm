;; opts-file-targets
;; 收集 opts 中指向文件的流目标（符号目标不落盘）。
;;
;; 语法
;; ----
;; (opts-file-targets opts)
;;
;; 参数
;; ----
;; opts : list?
;; opts plist。
;;
;; 返回值
;; -----
;; list? of string
;; opts 中带模式键且值为字符串的流目标列表（保持出现顺序）。

(import (scheme base) (liii check) (liii gfsh redirect-scope))

(check-set-mode! 'report-failed)

;; 文件目标被收集
(check (opts-file-targets '(:stdout "o.txt" :stderr "e.txt"))
  =>
  '("e.txt" "o.txt")
) ;check

;; 符号目标（discard 等）不收集
(check (opts-file-targets '(:stdout discard)) => '())

;; 空 opts 返回空
(check (opts-file-targets '()) => '())

;; 非模式键的值不收集
(check (opts-file-targets '(:timeout 10)) => '())

;; 参数个数错误
(check-catch 'wrong-number-of-args (opts-file-targets))
(check-catch 'wrong-number-of-args (opts-file-targets '() #f))

(check-report)
