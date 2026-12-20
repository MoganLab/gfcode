;; snapshot
;; 将规划状态序列化为可持久化的 JSON 数据。
;;
;; 语法
;; ----
;; (snapshot s)
;;
;; 参数
;; ----
;; s : plan-state 规划状态。
;;
;; 返回值
;; ----
;; list
;; 含 enabled、executing、toolsBeforePlanMode 与 todos 字段的可写关联列表。
;; 有模型快照时 modelBeforePlanMode 只保存 provider、modelId。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (liii json) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define plan (accept-plan (toggle-plan initial-state '("read")) '("A")))

(define exec (start-execution plan))

(define snap-plan (snapshot plan))

(define snap-exec (snapshot exec))
(check (json-ref-boolean snap-plan "enabled" #f) => #t)
(check (json-ref-boolean snap-exec "executing" #f) => #t)
(check (json-ref snap-plan "toolsBeforePlanMode") => #("read"))

(define todo0 (json-ref (json-ref snap-exec "todos") 0))
(check (json-ref todo0 "text") => "A")
(check (json-ref-boolean todo0 "completed" #f) => #f)

(check-report)
