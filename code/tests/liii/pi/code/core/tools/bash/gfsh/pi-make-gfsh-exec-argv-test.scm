;; pi-make-gfsh-exec-argv
;; 构造派生 gfsh 的子进程 argv 列表
;;
;; 语法
;; ----
;; (pi-make-gfsh-exec-argv command)
;;
;; 参数
;; ----
;; command : string?，需要执行的命令文本
;;
;; 返回值
;; ------
;; list?，包含可执行文件及对应参数的字符串列表

(import (scheme base)
  (liii check)
  (liii string)
  (liii pi code core tools bash gfsh)
) ;import

(check-set-mode! 'report-failed)

(let ((argv (pi-make-gfsh-exec-argv "echo test")))
  (check-true (pair? argv))
  (check-true (> (length argv) 1))
  ;; 首元素为可执行程序路径
  (check-true (string? (car argv)))
  ;; 尾部参数包含 -c 与命令内容
  (check-true (string-contains? (car (reverse argv)) "echo test"))
) ;let

(check-report)
