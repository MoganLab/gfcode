;; command-standard-head
;; command -p 兜底：当前 PATH 落空时改用平台标准 PATH 解析出的绝对路径作命令头。
;;
;; 语法
;; ----
;; (command-standard-head head p?)
;;
;; 参数
;; ----
;; head : string?
;; 命令头（裸名）。
;; p? : boolean?
;; 是否启用了 -p 兜底。
;;
;; 返回值
;; -----
;; #f 或 string?
;; p? 为 #t 且当前 PATH 落空时，返回平台标准 PATH 解析出的绝对路径；
;; 其余情况（未启用 -p、已含路径、标准 PATH 也落空）返回 #f，交常规解析。

(import (scheme base) (liii check) (liii gfsh builtin command))

(check-set-mode! 'report-failed)

;; 未启用 -p：直接返回 #f
(check-false (command-standard-head "echo" #f))

;; 启用 -p 但命令在 PATH 中找到（echo）：返回 #f（无需兜底）
;; （echo 通常在 PATH 中，标准 PATH 也不兜底）
(check-false (command-standard-head "echo" #t))

;; 启用 -p 且 PATH 落空的不存在命令：标准 PATH 也无则返回 #f
;; （gfsh_no_such_cmd_xyz 在标准 PATH 也找不到）
(check-false (command-standard-head "gfsh_no_such_cmd_xyz" #t))

;; 参数个数错误
(check-catch 'wrong-number-of-args (command-standard-head "echo"))
(check-catch 'wrong-number-of-args (command-standard-head "echo" #t #f))

(check-report)
