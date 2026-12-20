;; ctx-set-cwd-unknown!
;; 将上下文的工作目录标记为无法静态确定，后续相对写目标据此 fail-closed。
;;
;; 语法
;; ----
;; (ctx-set-cwd-unknown! ctx)
;;
;; 参数
;; ----
;; ctx : 上下文向量
;;
;; 返回值
;; ----
;; 未指定（副作用：置 cwd-known 标志为 #f）。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(check (ctx-cwd-known? ctx) => #t)
(ctx-set-cwd-unknown! ctx)
(check (ctx-cwd-known? ctx) => #f)
(check (ctx-cwd ctx) => "/ws")

(check-report)
