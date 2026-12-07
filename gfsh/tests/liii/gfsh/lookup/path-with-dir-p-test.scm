;; path-with-dir?
;; 判断命令名是否含路径分隔符或盘符前缀（显式全路径）。
;;
;; 语法
;; ----
;; (path-with-dir? name)
;;
;; 参数
;; ----
;; name : string?
;; 命令头字符串。
;;
;; 返回值
;; ----
;; boolean?
;; 含正斜杠返回 #t；Windows 上含反斜杠或盘符前缀（如 C:foo）也返回 #t；
;; 纯裸名（如 ls、scoop）返回 #f。

(import (scheme base) (liii check) (liii os) (liii gfsh lookup))

(check-set-mode! 'report-failed)

;; 含正斜杠的路径：跨平台均为 #t
(check-true (path-with-dir? "/bin/ls"))
(check-true (path-with-dir? "usr/bin/ls"))
(check-true (path-with-dir? "./ls"))

;; 纯裸名：#f
(check-true (not (path-with-dir? "ls")))
(check-true (not (path-with-dir? "scoop")))

(when (os-windows?)
  ;; Windows 反斜杠与盘符前缀
  (check-true (path-with-dir? "C:\\Windows\\System32\\cmd.exe"))
  (check-true (path-with-dir? "System32\\cmd.exe"))
  (check-true (path-with-dir? "C:cmd"))
) ;when

(check-report)
