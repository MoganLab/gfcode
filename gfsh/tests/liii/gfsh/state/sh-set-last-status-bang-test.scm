;; sh-set-last-status!
;; 设置上一条已执行命令的退出码（bash 特殊参数 $? 的存储）。
;;
;; 语法
;; ----
;; (sh-set-last-status! code)
;;
;; 参数
;; ----
;; code : integer?
;; 命令退出码。
;;
;; 返回值
;; -----
;; unspecified
;; 退出码按 mod 256 归一化（bash 语义：256->0、257->1、-1->255）后存储，
;; 供 sh-last-status / sh-var-ref "?" 读取。

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

;; 基本设置与读取
(sh-set-last-status! 0)
(check (sh-last-status) => 0)
(sh-set-last-status! 5)
(check (sh-last-status) => 5)

;; mod 256 归一化：256->0、257->1、512->0
(sh-set-last-status! 256)
(check (sh-last-status) => 0)
(sh-set-last-status! 257)
(check (sh-last-status) => 1)
(sh-set-last-status! 512)
(check (sh-last-status) => 0)

;; 负数按 bash 语义归一化：-1->255
(sh-set-last-status! -1)
(check (sh-last-status) => 255)
(sh-set-last-status! -256)
(check (sh-last-status) => 0)

;; 与 $? 取值的一致性
(sh-set-last-status! 99)
(check (sh-var-ref "?") => "99")

;; 复位
(sh-set-last-status! 0)

(check-report)
