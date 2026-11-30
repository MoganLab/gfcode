;; main
;; gf sh 子命令在 gf 工具框架下的入口过程。
;;
;; 语法
;; ----
;; (main)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; 不返回
;; 读取命令行参数，去掉 "sh" 前缀后分派到 (gfsh-main)，并以退出状态码退出。
;;
;; 说明
;; ----
;; main 实质为 (exit (gfsh-main))，会直接退出进程，故仅验证其为无参过程，
;; 不在测试中真正调用；实际分派行为由 gfsh-main 与 run-gfsh-cli 的测试覆盖。

(import (scheme base) (liii check) (liii gfsh tool))

(check-set-mode! 'report-failed)

;; 验证 main 过程存在且为过程
(check-true (procedure? main))

(check-report)
