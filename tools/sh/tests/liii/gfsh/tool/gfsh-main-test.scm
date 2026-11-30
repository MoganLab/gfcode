;; gfsh-main
;; gf sh 命令行主入口程序。
;;
;; 语法
;; ----
;; (gfsh-main)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; -----
;; integer?
;; 退出状态码。

(import (scheme base) (liii check) (liii gfsh tool))

(check-set-mode! 'report-failed)

;; 验证 gfsh-main 过程存在
(check-true (procedure? gfsh-main))

(check-report)
