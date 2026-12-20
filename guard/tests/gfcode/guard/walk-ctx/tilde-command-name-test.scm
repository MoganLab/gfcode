;; tilde-command-name
;; 命令头是波浪号开头（~/bin/tool、~）时返回展开前的词面路径，否则 #f。
;;
;; 语法
;; ----
;; (tilde-command-name head)
;;
;; 参数
;; ----
;; head : any?
;; 命令头节点。
;;
;; 返回值
;; ----
;; string? 或 #f
;; sh-tilde 或纯 sh-concat（含 sh-tilde）时返回保留 ~ 的字符串；否则 #f。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

;; 纯 ~ 命令头。
(check (tilde-command-name '(sh-tilde)) => "~")
;; ~ + 字面拼接，保留 ~ 字面。
(check (tilde-command-name '(sh-concat (sh-tilde) "/bin/x")) => "~/bin/x")
;; 普通字符串命令头不是波浪号头。
(check (tilde-command-name "git") => #f)
;; 含变量的命令头不视为波浪号头。
(check (tilde-command-name '(sh-concat (sh-tilde) (sh-ref PATH))) => #f)

(check-report)
