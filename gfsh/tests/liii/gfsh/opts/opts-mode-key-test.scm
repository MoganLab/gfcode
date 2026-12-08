;; opts-mode-key
;; 重定向的主选项 → 模式选项。
;;
;; 语法
;; ----
;; (opts-mode-key key)
;;
;; 参数
;; ----
;; key : symbol?
;; 主流选项（:stdout 或 :stderr）。
;;
;; 返回值
;; -----
;; :stdout → :stdout-mode，:stderr → :stderr-mode；其余 key 返回 #f。

(import (scheme base) (liii check) (liii gfsh opts))

(check-set-mode! 'report-failed)

;; :stdout 映射到 :stdout-mode
(check (opts-mode-key :stdout) => :stdout-mode)

;; :stderr 映射到 :stderr-mode
(check (opts-mode-key :stderr) => :stderr-mode)

;; 其余 key 返回 #f
(check (opts-mode-key :stdin) => #f)
(check (opts-mode-key :timeout) => #f)
(check (opts-mode-key 'foo) => #f)

;; 参数个数错误
(check-catch 'wrong-number-of-args (opts-mode-key))
(check-catch 'wrong-number-of-args (opts-mode-key :stdout #f))

(check-report)
