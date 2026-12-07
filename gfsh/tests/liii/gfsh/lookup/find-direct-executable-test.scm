;; find-direct-executable
;; 对含路径的命令名，按 PATHEXT 候选在给定位置查找可直接执行者。
;;
;; 语法
;; ----
;; (find-direct-executable name)
;;
;; 参数
;; ----
;; name : string?
;; 含路径的命令名（如 C:\Windows\System32\cmd）。
;;
;; 返回值
;; ----
;; string? 或 #f
;; 命中 PATHEXT 候选时返回首个可执行文件的完整路径字符串；
;; 全部落空返回 #f。

(import (scheme base)
  (scheme char)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh lookup)
) ;import

(check-set-mode! 'report-failed)

(when (os-windows?)
  ;; 不带扩展名的 cmd 经 PATHEXT 候选命中 cmd.exe
  (let ((r (find-direct-executable "C:\\Windows\\System32\\cmd")))
    (check-true (string? r))
    (check-true (string-contains? (string-downcase r) "cmd.exe"))
  ) ;let
  ;; 已带扩展名直接判断
  (let ((r (find-direct-executable "C:\\Windows\\System32\\cmd.exe")))
    (check-true (string? r))
  ) ;let
  ;; 不存在返回 #f
  (check-true (not (find-direct-executable "C:\\no\\such\\xyz")))
) ;when

(when (not (os-windows?))
  (let ((r (find-direct-executable "/bin/sh")))
    (check-true (string? r))
  ) ;let
  (check-true (not (find-direct-executable "/no/such/xyz")))
) ;when

(check-report)
