;; make-ctx
;; 构造一个 cwd 已知的分析上下文（变量表初始为空）。
;;
;; 语法
;; ----
;; (make-ctx cwd)
;;
;; 参数
;; ----
;; cwd : string?
;; 初始工作目录。
;;
;; 返回值
;; ----
;; vector?
;; 三元素向量：cwd、cwd-known 标志、变量表。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(check (ctx-cwd ctx) => "/ws")
(check (ctx-cwd-known? ctx) => #t)

(check-report)
