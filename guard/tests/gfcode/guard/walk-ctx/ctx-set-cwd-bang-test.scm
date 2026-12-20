;; ctx-set-cwd!
;; 将上下文的工作目录更新为给定路径，并标记 cwd 已知。
;;
;; 语法
;; ----
;; (ctx-set-cwd! ctx cwd)
;;
;; 参数
;; ----
;; ctx : 上下文向量
;; cwd : string?
;;
;; 返回值
;; ----
;; 未指定（副作用：更新 ctx 的 cwd 与 cwd-known 标志）。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(ctx-set-cwd-unknown! ctx)
(ctx-set-cwd! ctx "/new")
(check (ctx-cwd ctx) => "/new")
(check (ctx-cwd-known? ctx) => #t)

(check-report)
