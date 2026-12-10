;; pi-startup-profile?
;; 判断 TUI 启动剖析开关是否开启。
;;
;; 语法
;; ----
;; (pi-startup-profile?) -> boolean
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; boolean
;; 环境变量 PI_STARTUP_PROFILE 为 off、0、false、no（大小写与首尾空白不敏感）时
;; 返回 #f；未设置或为任何其它非空取值时返回 #t。
;; 读取异常不影响调用本身（始终返回布尔值）。

(import (liii check) (liii os) (liii pi app cli startup-profile))

(check-set-mode! 'report-failed)

;; 1. 未设置环境变量：关闭（#f）
(unsetenv "PI_STARTUP_PROFILE")
(check (pi-startup-profile?) => #f)

;; 2. 关闭取值：大小写与首尾空白不敏感
(for-each (lambda (value)
            (putenv "PI_STARTUP_PROFILE" value)
            (check (pi-startup-profile?) => #f)
          ) ;lambda
  '("off" "0" "false" "no" "OFF" "Off" "  off  " "\tno\t")
) ;for-each

;; 3. 其它非空取值：开启（#t）
(for-each (lambda (value)
            (putenv "PI_STARTUP_PROFILE" value)
            (check (pi-startup-profile?) => #t)
          ) ;lambda
  '("on" "1" "true" "yes" "debug" "ON" "Yes" " anything ")
) ;for-each

;; 4. 恢复未设置状态
(unsetenv "PI_STARTUP_PROFILE")
(check (pi-startup-profile?) => #f)

(check-report)
