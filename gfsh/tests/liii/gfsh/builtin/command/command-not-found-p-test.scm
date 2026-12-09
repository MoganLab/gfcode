;; command-not-found-p
;; 判定裸名命令在 PATH 中是否无可执行文件。
;;
;; 语法
;; ----
;; (command-not-found? head)
;;
;; 参数
;; ----
;; head : string?
;; 命令头（裸名或带路径）。
;;
;; 返回值
;; -----
;; boolean?
;; 裸名且 PATH 中无可执行文件返回 #t；已含路径或 PATH 中存在可执行文件返回 #f。

(import (scheme base) (liii check) (liii gfsh builtin command))

(check-set-mode! 'report-failed)

;; 裸名且 PATH 中无此命令：返回 #t
(check-true (command-not-found? "gfsh_no_such_cmd_xyz"))

;; 带路径分隔符的命令头不是裸名：返回 #f（不做 PATH 查找）
(check-false (command-not-found? "./some_local_cmd_xyz"))
(check-false (command-not-found? "/usr/bin/gfsh_no_such_cmd_xyz"))

;; 非字符串：返回 #f（bare-head? 要求 string?）
(check-false (command-not-found? 'echo))

;; 参数个数错误
(check-catch 'wrong-number-of-args (command-not-found?))
(check-catch 'wrong-number-of-args (command-not-found? "echo" #f))

(check-report)
