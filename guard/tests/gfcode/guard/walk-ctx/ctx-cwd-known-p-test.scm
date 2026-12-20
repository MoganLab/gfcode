;; ctx-cwd-known?
;; 判断分析上下文的当前目录是否仍可静态确定。
;;
;; 语法
;; ----
;; (ctx-cwd-known? ctx)
;;
;; 参数
;; ----
;; ctx : 上下文向量
;; make-ctx 构造，或经 ctx-set-cwd-unknown! 变更后。
;;
;; 返回值
;; ----
;; boolean?
;; #t 表示 cwd 可定，#f 表示已被标记未知（如 cd 到动态目录）。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(check (ctx-cwd-known? ctx) => #t)
(ctx-set-cwd-unknown! ctx)
(check (ctx-cwd-known? ctx) => #f)
(ctx-set-cwd! ctx "/back")
(check (ctx-cwd-known? ctx) => #t)

(check-report)
