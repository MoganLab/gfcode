;; sh-msys-mapped-path
;; MSYS 目标路径映射为真实 Windows 路径：/tmp/... → 真实临时目录，
;; /c/... → C:/...。仅 Windows 生效，不可映射挂载点（/usr 等）与非 MSYS
;; 路径返回 #f。供调用点判断能否生成可直接执行的改写命令。
;;
;; 语法
;; ----
;; (sh-msys-mapped-path target)
;;
;; 参数
;; ----
;; target : any
;; 待映射的路径（通常为以 / 开头的 MSYS 风格字符串）。
;;
;; 返回值
;; -----
;; string? 或 #f
;; Windows 上可映射路径（/tmp、单字母盘符）返回真实 Windows 路径字符串
;; （临时目录取环境变量 TMP 的真实值，反斜杠分隔符保留底层原样）；
;; 不可映射挂载点（/usr 等）、非 MSYS 路径、非字符串、非 Windows 平台一律返回 #f。

(import (scheme base) (liii check) (liii os) (liii gfsh state))

(check-set-mode! 'report-failed)

;; 非 MSYS 路径与非字符串一律返回 #f（与平台无关）
(check-false (sh-msys-mapped-path "C:/Users"))
(check-false (sh-msys-mapped-path "relative/path"))
(check-false (sh-msys-mapped-path ""))
(check-false (sh-msys-mapped-path 42))

(when (os-windows?)
  ;; 盘符映射 /c/... → C:/...，/c → C:/，/c/ → C:/
  (check (sh-msys-mapped-path "/c/Users/darcy") => "C:/Users/darcy")
  (check (sh-msys-mapped-path "/c") => "C:/")
  (check (sh-msys-mapped-path "/d/src") => "D:/src")
  ;; /tmp/... → 真实临时目录（环境变量 TMP 的值）拼接余下路径
  (check-true
    (string=? (sh-msys-mapped-path "/tmp/test.txt")
      (string-append (or (getenv "TMP") (getenv "TEMP")) "/test.txt")
    ) ;string=?
  ) ;check-true
  ;; 不可映射挂载点返回 #f
  (check-false (sh-msys-mapped-path "/usr/bin"))
) ;when

(unless (os-windows?)
  ;; 非 Windows：即便以 / 开头也不映射（sh-msys-drive-path? 已按平台门控）
  (check-false (sh-msys-mapped-path "/tmp/x"))
  (check-false (sh-msys-mapped-path "/c/x"))
) ;unless

(check-report)
