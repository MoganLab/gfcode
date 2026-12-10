;; eval-env-command
;; KEY=VAL cmd 的前缀赋值（spec 4.5），以及 env 自身终止性选项的派生。
;;
;; 语法
;; ----
;; (eval-env-command args opts ev)
;;
;; 参数
;; ----
;; args : list?
;; 参数列表，前缀形如 "KEY=VAL" 的项解析为临时环境变量，首个非赋值项起为命令；
;; 若首个非赋值项是 env 的终止性选项（--version/--help），则派生真实 env。
;; opts : list?
;; opts plist。
;; ev : procedure?
;; 公开的 sh-stem-eval，用于展开赋值值与命令替换。
;;
;; 返回值
;; -----
;; integer?
;; 命令退出码；无命令名（全是赋值）时返回 0；无参数的裸 env 派生真实
;; env 二进制打印当前环境并返回其退出码。

(import (scheme base) (liii check) (liii gfsh eval) (liii gfsh eval command))

(check-set-mode! 'report-failed)

;; 纯赋值（无命令名）返回 0
(check (eval-env-command '("FOO=bar") '() sh-stem-eval) => 0)

;; 赋值 + 命令：返回命令退出码
(check (eval-env-command '("FOO=bar" "true") '() sh-stem-eval) => 0)
(check (eval-env-command '("FOO=bar" "false") '() sh-stem-eval) => 1)

;; 无赋值，直接命令
(check (eval-env-command '("echo" "hi") '() sh-stem-eval) => 0)

;; 无参数的裸 env：POSIX 规定此时打印当前环境，gfsh 派生真实 env 二进制
;; 完成打印并返回 0，而非静默返回 0 无输出。
(check (eval-env-command '() '() sh-stem-eval) => 0)

;; env 自身的终止性选项（--version/--help）派生真实 env 二进制，由其打印
;; 版本/帮助并退出（退出码 0），而非误把选项当成子命令。只认跨实现（GNU/
;; uutils）通用的长形式，短形式 -V/-h 在 GNU env 上不存在。
(check (eval-env-command '("--version") '() sh-stem-eval) => 0)
(check (eval-env-command '("--help") '() sh-stem-eval) => 0)
;; 终止性选项前的前缀赋值不再被当成子命令环境，整条派生给真实 env。
(check (eval-env-command '("--version" "git" "status") '() sh-stem-eval) => 0)

;; 参数个数错误
(check-catch 'wrong-number-of-args (eval-env-command '("FOO=bar") '()))
(check-catch 'wrong-number-of-args
  (eval-env-command '("FOO=bar") '() sh-stem-eval #f)
) ;check-catch

(check-report)
