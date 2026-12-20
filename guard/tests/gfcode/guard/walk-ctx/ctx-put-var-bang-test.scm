;; ctx-put-var!
;; 在上下文中记录一个变量赋值；同名变量更新值，否则新增条目。
;;
;; 语法
;; ----
;; (ctx-put-var! ctx name val)
;;
;; 参数
;; ----
;; ctx : 上下文向量
;; name : string?
;; 变量名，与 sh-ref 节点中的字符串对应。
;; val : string? 或 #f
;; 变量值；#f 表示变量被赋为不可静态确定的内容。
;;
;; 返回值
;; ----
;; 未指定（副作用：更新 ctx 变量表）。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))
(ctx-put-var! ctx "OUT" "a.txt")
(check (expand-word-to-string '(sh-ref "OUT") ctx) => "a.txt")
(ctx-put-var! ctx "OUT" "b.txt")
(check (expand-word-to-string '(sh-ref "OUT") ctx) => "b.txt")
(ctx-put-var! ctx "NEW" #f)
(check (expand-word-to-string '(sh-ref "NEW") ctx) => #f)

(check-report)
