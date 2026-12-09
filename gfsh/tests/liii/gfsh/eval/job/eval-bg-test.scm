;; eval-bg
;; 后台异步派生子进程，立即返回 0，不阻塞等待。
;;
;; 语法
;; ----
;; (eval-bg cmd opts ev)
;;
;; 参数
;; ----
;; cmd : list? 或 symbol?
;; 后台执行的命令节点（简单命令直接异步派生；组合子序列化为 stem 交给 gf sh 子进程）。
;; opts : list?
;; opts plist。
;; ev : procedure?
;; 公开的 sh-stem-eval，展开参数时作为回调。
;;
;; 返回值
;; -----
;; integer? 固定返回 0（不阻塞等待子进程）。

(import (scheme base) (liii check) (liii gfsh eval) (liii gfsh eval job))

(check-set-mode! 'report-failed)

;; 简单命令后台派生：立即返回 0
(check (eval-bg '(true) '() sh-stem-eval) => 0)

;; echo 后台派生：立即返回 0
(check (eval-bg '(echo "bg") '() sh-stem-eval) => 0)

;; 组合子后台：序列化为 gf sh 子进程，仍返回 0
(check (eval-bg '(sh-and (true) (true)) '() sh-stem-eval) => 0)

;; 非命令节点报错
(check-catch 'value-error (eval-bg "not-a-node" '() sh-stem-eval))

;; 参数个数错误
(check-catch 'wrong-number-of-args (eval-bg '(true) '()))
(check-catch 'wrong-number-of-args (eval-bg '(true) '() sh-stem-eval #f))

(check-report)
