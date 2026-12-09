;; eval-pipe-node
;; 管道节点入口：剥外层重定向 + 逐级串联（内存管道）。
;;
;; 语法
;; ----
;; (eval-pipe-node stem opts ev)
;;
;; 参数
;; ----
;; stem : list?
;; sh-pipe 节点（(sh-pipe member ...)），可被外层重定向包裹。
;; opts : list?
;; 外层 opts plist（含 :stdout 等作用于整条管道的选项）。
;; ev : procedure?
;; 公开的 sh-stem-eval，内含安全扫描；展开参数与重定向目标时作为回调。
;;
;; 返回值
;; -----
;; integer?
;; 管道退出码：中途命令失败不短路，取首个失败码（pipefail 语义）。

(import (scheme base) (liii check) (liii gfsh eval) (liii gfsh eval pipe))

(check-set-mode! 'report-failed)

;; 简单管道：echo | echo，返回 0
(check (eval-pipe-node '(sh-pipe (echo "x") (echo "y")) '() sh-stem-eval) => 0)

;; 全成功返回 0
(check (eval-pipe-node '(sh-pipe (true) (true)) '() sh-stem-eval) => 0)

;; 末级失败取末级退出码（无中途失败）
(check (eval-pipe-node '(sh-pipe (true) (false)) '() sh-stem-eval) => 1)

;; 首级失败：不短路，取首个失败码（pipefail 语义）
(check (eval-pipe-node '(sh-pipe (false) (true)) '() sh-stem-eval) => 1)

;; 单级管道等价于单条命令
(check (eval-pipe-node '(sh-pipe (true)) '() sh-stem-eval) => 0)

;; 参数个数错误
(check-catch 'wrong-number-of-args (eval-pipe-node '(sh-pipe (true)) '()))
(check-catch 'wrong-number-of-args
  (eval-pipe-node '(sh-pipe (true)) '() sh-stem-eval #f)
) ;check-catch

(check-report)
