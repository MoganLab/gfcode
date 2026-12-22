;; bash-invocation
;; 构造固定字段的 bash invocation 关联列表。
;;
;; 语法
;; ----
;; (bash-invocation command sargs dyn? perms targets)
;;
;; 参数
;; ----
;; command : string?
;; 命令名。
;;
;; sargs : list?
;; 静态参数列表。
;;
;; dyn? : 任意
;; 动态参数标记。
;;
;; perms : 任意
;; 权限请求（未用，保留接口对称）。
;;
;; targets : list?
;; 写目标列表。
;;
;; 返回值
;; ----
;; list?
;; 含 tool/command/args/dynamic-command?/dynamic-args?/write-target 的关联列表。

(import (scheme base) (liii check) (gfcode guard command find))
(check-set-mode! 'report-failed)

(define (ref inv key)
  (cdr (assq key inv))
) ;define

(let ((inv (bash-invocation "ls" '("-l") #f '() '())))
  (check (ref inv 'tool) => "bash")
  (check (ref inv 'command) => "ls")
  (check (ref inv 'args) => '("-l"))
  (check (ref inv 'dynamic-command?) => #f)
  (check (ref inv 'dynamic-args?) => #f)
  (check (ref inv 'write-target) => '())
) ;let

(let ((inv (bash-invocation "rm" '("a") #t '() '("x"))))
  (check (ref inv 'dynamic-args?) => #t)
  (check (ref inv 'write-target) => '("x"))
) ;let

(check-report)
