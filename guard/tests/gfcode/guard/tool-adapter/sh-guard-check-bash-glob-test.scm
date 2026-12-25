;; sh-guard-check-bash
;; 含活动 glob 模式的命令经工具入口被明确拒绝，rule-id 为 block.globbing。
;; 引号/转义保护的字面通配符不被拒绝。
;;
;; 语法
;; ----
;; (sh-guard-check-bash command cwd policy)
;;
;; 参数
;; ----
;; command : string?
;; bash 命令文本。
;; cwd : string?
;; 工作区目录。
;; policy : sh-guard-policy?
;; 当前策略快照。
;;
;; 返回值
;; ------
;; sh-guard-decision?
;; 含 sh-glob 时 effect 为 block，violation rule-id 为 block.globbing。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii json)
  (liii gfsh parser)
  (gfcode guard config)
  (gfcode guard tool-adapter)
  (gfcode guard workspace)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define (effect decision)
  (sh-guard-decision-effect decision)
) ;define

(define (ids decision)
  (map sh-guard-violation-rule-id (sh-guard-decision-violations decision))
) ;define

(define default-policy
  (sh-guard-parse-policy
    (string->json (path-read-text (path (sh-guard-default-policy-path))))
  ) ;sh-guard-parse-policy
) ;define

(define ws (getcwd))

;; 含活动 glob 模式的命令被明确拒绝，rule-id 为 block.globbing。
(check (effect (sh-guard-check-bash "rm *.log" ws default-policy)) => 'block)
(check (ids (sh-guard-check-bash "rm *.log" ws default-policy))
  =>
  '("block.globbing")
) ;check
(check (effect (sh-guard-check-bash "cat a*.txt" ws default-policy)) => 'block)
(check (effect (sh-guard-check-bash "ls ?" ws default-policy)) => 'block)
(check (effect (sh-guard-check-bash "cat [abc].scm" ws default-policy))
  =>
  'block
) ;check
(check (effect (sh-guard-check-bash "echo [] [!]" ws default-policy)) => 'allow)
(check (effect (sh-guard-check-bash "echo []]" ws default-policy)) => 'block)
(check (effect (sh-guard-check-bash "echo [!]]" ws default-policy)) => 'block)
(check (effect (sh-guard-check-bash "echo $DIR/*.log" ws default-policy))
  =>
  'block
) ;check
(check (effect (sh-guard-check-bash "echo pre$(printf x)*.log" ws default-policy))
  =>
  'block
) ;check
(check (effect (sh-guard-check-bash "echo [$x]" ws default-policy)) => 'block)
(check (effect (sh-guard-check-bash "echo pre[$(printf x)]post" ws default-policy))
  =>
  'block
) ;check

(for-each
  (lambda (text)
    (let ((decision (sh-guard-check-bash text ws default-policy)))
      (check (effect decision) => 'block)
      (check (ids decision) => '("block.globbing"))
    ) ;let
  ) ;lambda
  '("echo [a\\*]" "echo [\\]]" "echo [a\"?\"]")
) ;for-each

;; 命令组合中的 glob 成员被拒绝。
(check (effect (sh-guard-check-bash "echo a && rm *.tmp" ws default-policy))
  =>
  'block
) ;check
(check (effect (sh-guard-check-bash "cat *.log | grep x" ws default-policy))
  =>
  'block
) ;check

;; 重定向目标含 glob 被拒绝。
(check (effect (sh-guard-check-bash "cat > *.out" ws default-policy)) => 'block)

;; 赋值值命令替换中的 glob 同样被拒绝。
(check (effect (sh-guard-check-bash "X=$(echo *.log)" ws default-policy))
  =>
  'block
) ;check
(check (ids (sh-guard-check-bash "X=$(echo *.log)" ws default-policy))
  =>
  '("block.globbing")
) ;check

;; 未引号 heredoc 正文命令替换中的 glob 同样被全树扫描拒绝。

(define heredoc-glob "cat <<EOF\n$(echo *.log)\nEOF")
(check (effect (sh-guard-check-bash heredoc-glob ws default-policy)) => 'block)
(check (ids (sh-guard-check-bash heredoc-glob ws default-policy))
  =>
  '("block.globbing")
) ;check
(check (effect (sh-guard-check-bash "cat <<'EOF'\n$(echo *.log)\nEOF" ws default-policy)
       ) ;effect
  =>
  'allow
) ;check

;; 引号/转义保护的字面通配符不被拒绝。
(check (effect (sh-guard-check-bash "echo '*.log'" ws default-policy))
  =>
  'allow
) ;check
(check (effect (sh-guard-check-bash "echo \\*.log" ws default-policy))
  =>
  'allow
) ;check

(check-report)
