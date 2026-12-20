;; ctx-restore!
;; 用快照覆盖上下文状态，用于子 shell / 管道 / 循环体内变更不外泄。
;;
;; 语法
;; ----
;; (ctx-restore! ctx snap)
;;
;; 参数
;; ----
;; ctx : 上下文向量
;; snap : vector?
;; ctx-snapshot 产生的快照。
;;
;; 返回值
;; ----
;; 未指定（副作用：用 snap 覆盖 ctx 的 cwd、cwd-known、变量表）。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(ctx-put-var! ctx "OUT" "a.txt")

(define snap (ctx-snapshot ctx))
(ctx-set-cwd! ctx "/other")
(ctx-set-cwd-unknown! ctx)
(ctx-put-var! ctx "OUT" "b.txt")
(ctx-put-var! ctx "EXTRA" "z")
(ctx-restore! ctx snap)
(check (ctx-cwd ctx) => "/ws")
(check (ctx-cwd-known? ctx) => #t)
(check (expand-word-to-string '(sh-ref "OUT") ctx) => "a.txt")
;; 恢复后变量表回到快照，EXTRA 不再静态可定为 "z"。
(check-true
  (not (equal? (expand-word-to-string '(sh-ref "EXTRA") ctx) "z"))
) ;check-true

(check-report)
