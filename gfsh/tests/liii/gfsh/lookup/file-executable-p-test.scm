;; file-executable?
;; 判断路径是否为可执行文件（Windows 认 PATHEXT 后缀，非 Windows 认 X_OK）。
;;
;; 语法
;; ----
;; (file-executable? p)
;;
;; 参数
;; ----
;; p : string?
;; 路径字符串。
;;
;; 返回值
;; ----
;; boolean?
;; 文件存在、非常规目录，且（Windows 上扩展名在 PATHEXT 内 / 非 Windows
;; 可执行权限）返回 #t；否则返回 #f。访问异常时返回 #f（不抛错）。

(import (scheme base) (liii check) (liii os) (liii string) (liii gfsh lookup))

(check-set-mode! 'report-failed)

(when (os-windows?)
  ;; 存在的 PATHEXT 文件为可执行
  (check-true (file-executable? "C:\\Windows\\System32\\cmd.exe"))
  ;; 不存在的路径为 #f
  (check-true (not (file-executable? "C:\\no\\such\\path\\xyz.exe")))
  ;; 目录不是可执行文件
  (check-true (not (file-executable? "C:\\Windows\\System32")))
  ;; 无扩展名文件即使存在也不视为 Windows 可执行（PATHEXT 规则）
  ;; 这里用不存在的无扩展名路径测，确保返回 #f 而非抛错
  (check-true (not (file-executable? "C:\\no\\such\\scoop")))
) ;when

(when (not (os-windows?))
  ;; 非 Windows：用 /bin/sh 存在则可执行
  (check-true (file-executable? "/bin/sh"))
  (check-true (not (file-executable? "/no/such/path/xyz")))
) ;when

(check-report)
