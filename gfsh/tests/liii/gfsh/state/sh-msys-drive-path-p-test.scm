;; sh-msys-drive-path?
;; 判定 MSYS/Git Bash 风格路径（/c/... /tmp/... 等），用于内建 cd 与
;; 重定向目标的路径校验。
;;
;; 语法
;; ----
;; (sh-msys-drive-path? target)
;;
;; 参数
;; ----
;; target : any?
;; 待校验的路径（通常为字符串）。
;;
;; 返回值
;; -----
;; boolean?
;; 仅 Windows 上、且 target 为非空且以 / 开头的字符串时返回 #t；
;; 非 Windows 平台或非 / 开头路径返回 #f。

(import (scheme base) (liii check) (liii os) (liii gfsh state))

(check-set-mode! 'report-failed)

;; 仅 Windows 上对 / 开头路径返回 #t；非字符串或非 Windows 平台返回 #f
(when (os-windows?)
  (check-true (sh-msys-drive-path? "/c"))
  (check-true (sh-msys-drive-path? "/c/Users/darcy"))
  (check-true (sh-msys-drive-path? "/tmp"))
  (check-true (sh-msys-drive-path? "/tmp/foo"))
  (check-true (sh-msys-drive-path? "/usr/bin"))
  ;; 已是 Windows 风格、相对路径、空串等不拦截
  (check-false (sh-msys-drive-path? "C:/Users/darcy"))
  (check-false (sh-msys-drive-path? "C:\\Users\\darcy"))
  (check-false (sh-msys-drive-path? "relative/path"))
  (check-false (sh-msys-drive-path? ""))
  (check-false (sh-msys-drive-path? 42))
) ;when

;; 非 Windows 平台上所有输入均返回 #f（不拦截）
(unless (os-windows?)
  (check-false (sh-msys-drive-path? "/c/Users/darcy"))
  (check-false (sh-msys-drive-path? "/tmp"))
) ;unless

(check-report)
