;; sh-guard-has-glob?
;; 全树扫描是否含 sh-glob 活动模式节点。与 gfsh 执行层预检一致，
;; 让 Guard 在审批阶段识别 globbing 并明确拒绝。
;;
;; 语法
;; ----
;; (sh-guard-has-glob? x) -> boolean?
;;
;; 参数
;; ----
;; x : any?
;; sh-stem AST 节点或参数。
;;
;; 返回值
;; ------
;; 含 sh-glob 节点时返回 #t，否则 #f。引号/转义保护的字面通配符
;; （普通字符串）返回 #f。

(import (scheme base) (liii check) (liii gfsh parser) (gfcode guard walker))
(check-set-mode! 'report-failed)

;; 活动 glob 参数
(check-true (sh-guard-has-glob? (bash->sh-stem "rm *.log")))
(check-true (sh-guard-has-glob? (bash->sh-stem "cat a*.txt")))
(check-true (sh-guard-has-glob? (bash->sh-stem "ls ?")))
(check-true (sh-guard-has-glob? (bash->sh-stem "cat [abc].scm")))

;; 引号/转义保护的字面通配符不是 sh-glob
(check-false (sh-guard-has-glob? (bash->sh-stem "echo '*.log'")))
(check-false (sh-guard-has-glob? (bash->sh-stem "echo \"*.log\"")))
(check-false (sh-guard-has-glob? (bash->sh-stem "echo \\*.log")))

;; 命令组合中的 glob 成员
(check-true (sh-guard-has-glob? (bash->sh-stem "echo a && rm *.tmp")))
(check-true (sh-guard-has-glob? (bash->sh-stem "cat *.log | grep x")))

;; 重定向目标含 glob
(check-true (sh-guard-has-glob? (bash->sh-stem "cat > *.out")))
(check-true (sh-guard-has-glob? (bash->sh-stem "cat < *.in")))

;; case 模式中的 glob 是模式匹配语义，不产生 sh-glob
(check-false (sh-guard-has-glob? (bash->sh-stem "case $f in *.scm) echo x ;; esac"))
) ;check-false

(check-true (sh-guard-has-glob? (bash->sh-stem "*.sh arg")))
(check-true (sh-guard-has-glob? (bash->sh-stem "$DIR/*.sh arg")))
(check-true (sh-guard-has-glob? (bash->sh-stem "case $x in $(echo *.txt)) echo ok ;; esac"))
) ;check-true
(check-true (sh-guard-has-glob? (bash->sh-stem "case $x in *) echo *.txt ;; esac"))
) ;check-true

;; 无 glob 的普通命令
(check-false (sh-guard-has-glob? (bash->sh-stem "echo hello")))
(check-false (sh-guard-has-glob? (bash->sh-stem "git status")))

(check-report)
