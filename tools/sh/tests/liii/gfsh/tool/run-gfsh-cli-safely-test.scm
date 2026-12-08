;; run-gfsh-cli-safely
;; 执行 gf sh 命令，并将运行时异常转换为简洁错误与退出码。
;;
;; 语法
;; ----
;; (run-gfsh-cli-safely args)
;;
;; 参数
;; ----
;; args : list?
;; 命令行参数字符串列表。
;;
;; 返回值
;; ------
;; integer?
;; 成功时返回命令退出码，发生异常时返回 1，不向调用方抛出异常。

(import (scheme base) (liii check) (liii gfsh tool))

(check-set-mode! 'report-failed)

(check (run-gfsh-cli-safely '("-c" "true")) => 0)
(check (run-gfsh-cli-safely '("-c" "echo \"$GFSH_TEST_UNBOUND_VARIABLE\""))
  =>
  1
) ;check

(check-report)
