;; sh-find-command-name?
;; 判断命令名是否为 Windows 上需拦截的裸名 find/find.exe。
;;
;; 语法
;; ----
;; (sh-find-command-name? name)
;;
;; 参数
;; ----
;; name : string?
;; 命令头字符串。
;;
;; 返回值
;; ----
;; boolean?
;; 非 Windows 或非裸名 find 返回 #f；Windows 上裸名 find/find.exe 返回 #t。
;; 含路径分隔符或盘符前缀的显式全路径不算裸名，返回 #f。

(import (scheme base) (liii check) (liii os) (liii gfsh resolve))

(check-set-mode! 'report-failed)

(when (os-windows?)
  ;; 裸名 find 与 find.exe 均识别
  (check-true (sh-find-command-name? "find"))
  (check-true (sh-find-command-name? "find.exe"))
  (check-true (sh-find-command-name? "FIND"))
  (check-true (sh-find-command-name? "FIND.EXE"))

  ;; 含路径/盘符的显式全路径不算裸名，不拦截
  (check-false (sh-find-command-name? "C:\\Windows\\System32\\find.exe"))
  (check-false (sh-find-command-name? "/usr/bin/find"))
  (check-false (sh-find-command-name? "./find.exe"))
  (check-false (sh-find-command-name? "shims\\find.exe"))

  ;; 仅含 find 子串的其它命令不拦截
  (check-false (sh-find-command-name? "findutils"))
  (check-false (sh-find-command-name? "refind"))
  (check-false (sh-find-command-name? "ls"))

  ;; 非字符串不拦截
  (check-false (sh-find-command-name? 123))
) ;when

;; 非 Windows：恒返回 #f，find 走原生 PATH
(when (not (os-windows?))
  (check-false (sh-find-command-name? "find"))
) ;when

(check-report)
