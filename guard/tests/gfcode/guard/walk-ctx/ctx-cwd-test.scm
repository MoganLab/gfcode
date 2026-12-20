;; ctx-cwd
;; 读取分析上下文的当前工作目录。
;;
;; 语法
;; ----
;; (ctx-cwd ctx)
;;
;; 参数
;; ----
;; ctx : 上下文向量
;; make-ctx 构造，或经 ctx-set-cwd!/ctx-restore! 变更后。
;;
;; 返回值
;; ----
;; string?
;; 当前工作目录字符串。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(check (ctx-cwd ctx) => "/ws")
(ctx-set-cwd! ctx "/other")
(check (ctx-cwd ctx) => "/other")

(check-report)
