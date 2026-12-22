;; ctx-mark-all-vars-unknown-bang
;; 将所有已跟踪变量标记为未知（#f，优先于 getenv 回退），用于循环发散
;; 无法收敛时的 fail-closed。cwd 不受影响。
;;
;; 语法
;; ----
;; (ctx-mark-all-vars-unknown! ctx)
;;
;; 参数
;; ----
;; ctx : vector?
;; make-ctx 产生的分析上下文。
;;
;; 返回值
;; ----
;; unspecified
;; 直接修改 ctx，所有已跟踪变量值变为 #f，cwd 保持不变。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(let ((c (make-ctx "/ws")))
  (ctx-put-var! c "D" "a")
  (ctx-put-var! c "E" "b")
  (ctx-mark-all-vars-unknown! c)
  ;; 通过快照向量检查变量值均为 #f。
  (let ((vars (vector-ref (ctx-snapshot c) 2)))
    (check (cdr (assoc "D" vars)) => #f)
    (check (cdr (assoc "E" vars)) => #f)
  ) ;let
  (check (ctx-cwd c) => "/ws")
  (check (ctx-cwd-known? c) => #t)
  ;; 引用变量展开为 #f（不回退 getenv）。
  (check (expand-word-to-string '(sh-ref "D") c) => #f)
) ;let

;; 空变量表不报错。
(let ((c (make-ctx "/ws")))
  (ctx-mark-all-vars-unknown! c)
  (check (ctx-cwd c) => "/ws")
) ;let

(check-report)
