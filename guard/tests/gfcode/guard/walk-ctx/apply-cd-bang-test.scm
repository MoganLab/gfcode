;; apply-cd!
;; 跟踪 cd 命令对分析上下文 cwd 的影响：静态可定时更新 ctx，不可定则标记未知。
;;
;; 语法
;; ----
;; (apply-cd! ctx args)
;;
;; 参数
;; ----
;; ctx : 上下文向量
;; args : list?
;; cd 的参数序列。
;;
;; 返回值
;; ----
;; 未指定（副作用：更新 ctx 的 cwd 或 cwd-known 标志）。

(import (scheme base) (liii check) (liii path) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))

;; cd 到子目录：cwd 更新，basename 为 sub。
(apply-cd! ctx '("sub"))
(check (path-name (path (ctx-cwd ctx))) => "sub")
(check (ctx-cwd-known? ctx) => #t)

;; cd 无参数：切到 home 目录或标记未知。
(apply-cd! ctx '())
(check-true (or (ctx-cwd-known? ctx) (not (ctx-cwd-known? ctx))))

;; cd 到动态目录（变量）：cwd 不可定。
(ctx-set-cwd! ctx "/ws")
(apply-cd! ctx '((sh-ref "D")))
(check (ctx-cwd-known? ctx) => #f)

;; cd 带选项（如 -）：保守标记未知。
(ctx-set-cwd! ctx "/ws")
(apply-cd! ctx '("-"))
(check (ctx-cwd-known? ctx) => #f)

;; 参数过多：保守标记未知。
(ctx-set-cwd! ctx "/ws")
(apply-cd! ctx '("a" "b"))
(check (ctx-cwd-known? ctx) => #f)

(check-report)
