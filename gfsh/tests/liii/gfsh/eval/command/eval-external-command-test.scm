;; eval-external-command
;; 外部命令派生：返回子进程退出码；命令不存在时输出 command not found 并返回 127。
;;
;; 语法
;; ----
;; (eval-external-command full-cmd opts)
;;
;; 参数
;; ----
;; full-cmd : list?
;; 已展开的命令列表，car 为可执行文件名或路径，其余为字符串参数。
;; opts : list?
;; opts plist（:stdout/:stderr/:timeout 等）。
;;
;; 返回值
;; ----
;; integer?
;; 子进程退出码；命令不存在返回 127（对齐 bash）。

(import (scheme base) (liii check) (liii os) (liii gfsh eval command))

(check-set-mode! 'report-failed)

;; 平台自带可执行文件：Windows 用 cmd.exe（/c 与其后命令须为单个参数），
;; POSIX 用 /bin/sh。

(define ok-cmd
  (if (os-windows?)
    (list "C:\\Windows\\System32\\cmd.exe" "/c exit 0")
    (list "/bin/sh" "-c" "exit 0")
  ) ;if
) ;define

(define fail-cmd
  (if (os-windows?)
    (list "C:\\Windows\\System32\\cmd.exe" "/c exit 3")
    (list "/bin/sh" "-c" "exit 3")
  ) ;if
) ;define

(check (eval-external-command ok-cmd '()) => 0)
(check (eval-external-command fail-cmd '()) => 3)

;; 不存在的命令：127
(check (eval-external-command '("gfsh_no_such_cmd_xyz") '()) => 127)

;; 参数个数错误
(check-catch 'wrong-number-of-args (eval-external-command ok-cmd))
(check-catch 'wrong-number-of-args (eval-external-command ok-cmd '() #f))

(check-report)
