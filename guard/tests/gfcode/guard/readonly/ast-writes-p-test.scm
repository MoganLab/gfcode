;; ast-writes?
;; 判定 sh-stem AST 是否含写文件/目录的意图。
;;
;; 语法
;; ----
;; (ast-writes? ast)
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产出的 sh-stem AST。
;;
;; 返回值
;; ----
;; boolean?
;; 含写意图返回 #t，可证安全返回 #f。写意图来源：写文件的重定向
;; （sh-out/sh-append/sh-err 指向真实文件）、恒变命令（rm/mkdir/cp 等）、
;; 多功能命令的非只读子命令（git push / npm install 等），以及内嵌在
;; 命令替换里的写意图。2>&1（标准错误并入标准输出）与 < 读输入不算写。

(import (scheme base) (liii check) (liii gfsh parser) (gfcode guard readonly))

(check-set-mode! 'report-failed)

;; 写文件的重定向：> / >> / 2> 指向真实文件即写意图。
(check-true (ast-writes? (bash->sh-stem "echo hi > out.txt")))
(check-true (ast-writes? (bash->sh-stem "echo hi >> out.txt")))
(check-true (ast-writes? (bash->sh-stem "echo a 2> err.log")))
;; 2>&1 把标准错误并入标准输出，不落盘，不算写。
(check-false (ast-writes? (bash->sh-stem "echo a 2>&1")))
;; 读输入 < 不影响只读约束。
(check-false (ast-writes? (bash->sh-stem "cat < in.txt")))

;; 恒变命令：不带重定向也直接拦截。
(check-true (ast-writes? (bash->sh-stem "rm foo")))
(check-true (ast-writes? (bash->sh-stem "mkdir newdir")))
(check-true (ast-writes? (bash->sh-stem "touch f")))
(check-true (ast-writes? (bash->sh-stem "mv a b")))
(check-true (ast-writes? (bash->sh-stem "cp a b")))
(check-true (ast-writes? (bash->sh-stem "chmod +x f")))

;; 多功能命令：只读子命令放行，其余子命令拦截。
(check-false (ast-writes? (bash->sh-stem "git status")))
(check-false (ast-writes? (bash->sh-stem "git log --oneline")))
(check-false (ast-writes? (bash->sh-stem "git diff HEAD")))
(check-true (ast-writes? (bash->sh-stem "git commit")))
(check-true (ast-writes? (bash->sh-stem "git push")))
(check-true (ast-writes? (bash->sh-stem "git checkout main")))
;; 未知/动态子命令 fail-closed（拦）。
(check-true (ast-writes? (bash->sh-stem "git $SUB")))
(check-true (ast-writes? (bash->sh-stem "git")))

;; npm / go / pip 多功能命令同理。
(check-false (ast-writes? (bash->sh-stem "npm ls")))
(check-true (ast-writes? (bash->sh-stem "npm install lodash")))
(check-false (ast-writes? (bash->sh-stem "go doc fmt")))
(check-true (ast-writes? (bash->sh-stem "go build")))
(check-false (ast-writes? (bash->sh-stem "pip list")))
(check-true (ast-writes? (bash->sh-stem "pip install x")))

;; 纯读命令与赋值放行。
(check-false (ast-writes? (bash->sh-stem "echo hi")))
(check-false (ast-writes? (bash->sh-stem "ls -la")))
(check-false (ast-writes? (bash->sh-stem "cat file")))
(check-false (ast-writes? (bash->sh-stem "grep pattern file")))
(check-false (ast-writes? (bash->sh-stem "FOO=bar echo $FOO")))
(check-false (ast-writes? (bash->sh-stem "true")))

;; 复合命令：任一支含写意图即整体写。
(check-true (ast-writes? (bash->sh-stem "echo a > b; rm c")))
(check-true (ast-writes? (bash->sh-stem "echo a; rm c")))
(check-false (ast-writes? (bash->sh-stem "echo a; echo b")))

;; 管道：tee 既是写命令，echo a | tee out.txt 即写。
(check-true (ast-writes? (bash->sh-stem "echo a | tee out.txt")))
(check-false (ast-writes? (bash->sh-stem "echo a | grep b")))

;; 命令替换内嵌写命令：echo $(rm x) 含写意图。
(check-true (ast-writes? (bash->sh-stem "echo $(rm x)")))

;; env 包装命令：跳过 K=V 赋值词后判定真实命令。
(check-true (ast-writes? (bash->sh-stem "env rm foo")))
(check-true (ast-writes? (bash->sh-stem "env FOO=bar rm foo")))
(check-false (ast-writes? (bash->sh-stem "env git status")))
(check-true (ast-writes? (bash->sh-stem "env git push")))

;; 动态参数不影响静态命令名判定：rm $FILE 仍拦。
(check-true (ast-writes? (bash->sh-stem "rm $FILE")))

;; while / if 结构体内命令参与分析。
(check-false (ast-writes? (bash->sh-stem "while true; do echo 1; done")))
(check-true (ast-writes? (bash->sh-stem "while true; do rm x; done")))

(check-report)
