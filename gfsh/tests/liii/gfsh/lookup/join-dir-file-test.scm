;; join-dir-file
;; 拼接目录与文件名，按平台补充分隔符。
;;
;; 语法
;; ----
;; (join-dir-file dir file)
;;
;; 参数
;; ----
;; dir : string?
;; 目录路径，可为空串。
;; file : string?
;; 文件名。
;;
;; 返回值
;; ----
;; string?
;; dir 为空直接返回 file；dir 已以分隔符结尾则直接拼接；
;; 否则在 dir 与 file 间补平台分隔符（Windows 为反斜杠，其它为正斜杠）。

(import (scheme base) (liii check) (liii os) (liii gfsh lookup))

(check-set-mode! 'report-failed)

;; 空目录直接返回文件名
(check (join-dir-file "" "ls") => "ls")

;; 目录以分隔符结尾直接拼接（兼容正反斜杠）
(check (join-dir-file "/usr/bin/" "ls") => "/usr/bin/ls")

;; 目录无尾分隔符时补充平台分隔符
(when (os-windows?)
  (check (join-dir-file "C:\\Windows" "cmd.exe") => "C:\\Windows\\cmd.exe")
) ;when
(when (not (os-windows?))
  (check (join-dir-file "/usr/bin" "ls") => "/usr/bin/ls")
) ;when

(check-report)
