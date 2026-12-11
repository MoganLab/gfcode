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
;; 仅 PI_STARTUP_PROFILE 为 on、1、true 或 yes 时返回 #t（忽略大小写及首尾空白）；
;; 未设置、空值及其他值均返回 #f。

(import (liii check) (liii os) (gfcode app cli startup-profile))

(check-set-mode! 'report-failed)

;; 1. 未设置环境变量：关闭（#f）
(unsetenv "PI_STARTUP_PROFILE")
(check (pi-startup-profile?) => #f)

;; 2. 关闭取值：大小写与首尾空白不敏感
(for-each (lambda (value)
            (putenv "PI_STARTUP_PROFILE" value)
            (check (pi-startup-profile?) => #f)
          ) ;lambda
  '("off" "0" "false" "no" "OFF" "Off" "  off  " "\tno\t" "" "  " "debug" "onn")
) ;for-each

;; 3. 仅明确开启值返回 #t
(for-each (lambda (value)
            (putenv "PI_STARTUP_PROFILE" value)
            (check (pi-startup-profile?) => #t)
          ) ;lambda
  '("on" "1" "true" "yes" "ON" "Yes" " TRUE\t")
) ;for-each

;; 4. 恢复未设置状态
(unsetenv "PI_STARTUP_PROFILE")
(check (pi-startup-profile?) => #f)

(check-report)
