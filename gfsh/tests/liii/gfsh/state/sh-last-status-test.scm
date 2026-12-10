;; sh-last-status
;; 读取上一条已执行命令的退出码（bash 特殊参数 $? 的存储）。
;;
;; 语法
;; ----
;; (sh-last-status)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; -----
;; integer?
;; 上一条命令的退出码（0-255，已 mod 256 归一化）。初始值为 0。

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

;; 初始/复位值为 0
(sh-set-last-status! 0)
(check (sh-last-status) => 0)

;; 设置后读取反映该值
(sh-set-last-status! 1)
(check (sh-last-status) => 1)
(sh-set-last-status! 127)
(check (sh-last-status) => 127)
(sh-set-last-status! 255)
(check (sh-last-status) => 255)

;; 与 sh-var-ref "?" 的一致性：$? 取值即 sh-last-status 的字符串形式
(sh-set-last-status! 42)
(check (sh-var-ref "?") => "42")
(check (sh-last-status) => 42)

;; 复位，避免污染后续测试
(sh-set-last-status! 0)

(check-report)
