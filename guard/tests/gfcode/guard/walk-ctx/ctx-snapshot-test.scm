;; ctx-snapshot
;; 保存上下文当前状态（cwd、cwd-known、变量表）的副本，用于子 shell / 管道 /
;; 循环边界隔离后恢复。快照独立于后续对 ctx 的变更（含同名变量的原地更新）。
;;
;; 语法
;; ----
;; (ctx-snapshot ctx)
;;
;; 参数
;; ----
;; ctx : 上下文向量
;;
;; 返回值
;; ----
;; vector?
;; 三元素快照向量，可直接传给 ctx-restore!。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(ctx-put-var! ctx "OUT" "a.txt")

(define snap (ctx-snapshot ctx))
(ctx-set-cwd! ctx "/other")
;; 更新已存在的同名变量（原地 set-cdr!），快照不应被污染。
(ctx-put-var! ctx "OUT" "b.txt")
(check (vector-ref snap 0) => "/ws")
(check (vector-ref snap 1) => #t)
(check (assoc "OUT" (vector-ref snap 2)) => '("OUT" . "a.txt"))

(check-report)
