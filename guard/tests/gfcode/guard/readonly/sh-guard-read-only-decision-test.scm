;; sh-guard-read-only-decision
;; 只读模式下根据 AST 写意图给出 block/continue 事件。
;;
;; 语法
;; ----
;; (sh-guard-read-only-decision ast)
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产出的 sh-stem AST。
;;
;; 返回值
;; ----
;; 'block 或 'continue
;; 只读开关生效且 AST 含写意图时返回 'block，否则返回 'continue。
;; 开关未开启时一律 'continue（只读模式不接管）。

(import (scheme base) (liii check) (liii gfsh parser) (gfcode guard readonly))

(check-set-mode! 'report-failed)

;; 开关未开启时一律 continue（即便含写意图）。
(check (sh-guard-read-only-decision (bash->sh-stem "rm foo")) => 'continue)
(check (sh-guard-read-only-decision (bash->sh-stem "echo hi > out.txt"))
  =>
  'continue
) ;check

;; 开关开启后写意图 -> block，安全 -> continue。
(sh-guard-read-only!)
(check (sh-guard-read-only-decision (bash->sh-stem "rm foo")) => 'block)
(check (sh-guard-read-only-decision (bash->sh-stem "echo hi > out.txt"))
  =>
  'block
) ;check
(check (sh-guard-read-only-decision (bash->sh-stem "git commit")) => 'block)
(check (sh-guard-read-only-decision (bash->sh-stem "echo hi")) => 'continue)
(check (sh-guard-read-only-decision (bash->sh-stem "git status")) => 'continue)
(check (sh-guard-read-only-decision (bash->sh-stem "ls -la")) => 'continue)

(check-report)
