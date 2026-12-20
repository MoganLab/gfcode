;; env-command-args
;; 跳过 env 的赋值参数与已支持的包装选项，返回实际内部命令参数列表。
;;
;; 语法
;; ----
;; (env-command-args args)
;;
;; 参数
;; ----
;; args : list?
;; env 命令的参数序列。
;;
;; 返回值
;; ----
;; list?
;; 去掉前导赋值与支持选项后的剩余参数；遇到终止性选项（--version/--help）
;; 返回空列表；不支持选项抛 sh-guard-analysis-error。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

;; 跳过前导赋值，返回内部命令。
(check (env-command-args '("FOO=bar" "git" "status")) => '("git" "status"))
;; -- 分隔后原样返回。
(check (env-command-args '("--" "git" "status")) => '("git" "status"))
;; -u 带一个参数后跳过。
(check (env-command-args '("-u" "FOO" "git")) => '("git"))
;; --version 终止，返回空。
(check (env-command-args '("--version" "git")) => '())
;; 无内部命令时返回空。
(check (env-command-args '("FOO=bar")) => '())

;; 不支持的选项抛 sh-guard-analysis-error。
(check-catch 'sh-guard-analysis-error
  (env-command-args '("-x" "git"))
) ;check-catch

(check-report)
