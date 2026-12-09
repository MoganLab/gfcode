;; eval-cmd-for-output
;; 命令替换：求值命令并返回其标准输出（剔除尾部空白）。
;;
;; 语法
;; ----
;; (eval-cmd-for-output cmd ev)
;;
;; 参数
;; ----
;; cmd : list? 或 symbol?
;; 命令节点（简单命令或 command/sh-cmd 等节点）。
;; ev : procedure?
;; 内建命令与 command 查询模式回填的求值器（公开 sh-stem-eval，
;; 内含安全扫描，保证嵌套命令替换也过安全检查）。
;;
;; 返回值
;; -----
;; string?
;; 命令的标准输出文本，尾部空白（含换行）被剔除。

(import (scheme base)
  (liii check)
  (liii string)
  (liii gfsh eval)
  (liii gfsh eval expand)
  (liii gfsh state)
) ;import

(check-set-mode! 'report-failed)

;; 外部命令：echo 输出被捕获，尾部换行剔除
(check (eval-cmd-for-output '(echo "hello") sh-stem-eval) => "hello")

;; 多参数 echo 输出以空格连接
(check (eval-cmd-for-output '(echo "a" "b" "c") sh-stem-eval) => "a b c")

;; 内建命令经 ev 求值并捕获 stdout
(check (eval-cmd-for-output '(echo "x") sh-stem-eval) => "x")

;; 命令替换尾部空白（含 Windows \r\n）被剔除
(check (string-contains? (eval-cmd-for-output '(echo "line") sh-stem-eval) "\n")
  =>
  #f
) ;check

;; 安全关键：嵌套 command rm 仍被 sh-check-safety! 拦截
(check-catch 'security-error
  (eval-cmd-for-output '(command "rm" "-rf" "x") sh-stem-eval)
) ;check-catch

;; 参数个数错误
(check-catch 'wrong-number-of-args (eval-cmd-for-output '(echo "x")))
(check-catch 'wrong-number-of-args
  (eval-cmd-for-output '(echo "x") sh-stem-eval #f)
) ;check-catch

(check-report)
