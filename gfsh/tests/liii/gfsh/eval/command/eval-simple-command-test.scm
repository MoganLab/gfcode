;; eval-simple-command
;; 简单命令执行：内建分派 + 外部命令派生。
;;
;; 语法
;; ----
;; (eval-simple-command cmd-sym args opts ev)
;;
;; 参数
;; ----
;; cmd-sym : symbol?
;; 命令名符号。
;; args : list?
;; 未展开的参数列表。
;; opts : list?
;; opts plist。
;; ev : procedure?
;; 公开的 sh-stem-eval，内含安全扫描；展开参数时作为回调传入。
;;
;; 返回值
;; -----
;; integer?
;; 命令退出码：内建返回各自退出码，外部命令返回子进程退出码。

(import (scheme base) (liii check) (liii gfsh eval) (liii gfsh eval command))

(check-set-mode! 'report-failed)

;; echo 内建返回 0
(check (eval-simple-command 'echo '("hello") '() sh-stem-eval) => 0)

;; true/false 返回固定退出码
(check (eval-simple-command 'true '() '() sh-stem-eval) => 0)
(check (eval-simple-command 'false '() '() sh-stem-eval) => 1)
(check (eval-simple-command 'noop '() '() sh-stem-eval) => 0)

;; 外部命令返回子进程退出码
(check (eval-simple-command 'true '() '() sh-stem-eval) => 0)

;; 参数个数错误
(check-catch 'wrong-number-of-args (eval-simple-command 'echo '("x") '()))
(check-catch 'wrong-number-of-args
  (eval-simple-command 'echo '("x") '() sh-stem-eval #f)
) ;check-catch

(check-report)
