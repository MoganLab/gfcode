;; find-walk
;; 把 find 自身与内嵌执行动作展开为完整 invocation 列表。
;;
;; 语法
;; ----
;; (find-walk sargs args deps)
;;
;; 参数
;; ----
;; sargs : list?
;; 已静态展开的 find 参数。
;;
;; args : list?
;; 原始词列表（用于动态性判断）。
;;
;; deps : list?
;; 关联列表，含 command-permissions / permission-targets / make-ctx / ctx /
;; set-unknown / dynamic-word? 依赖函数。
;;
;; 返回值
;; ----
;; list?
;; 每项为 bash invocation 关联列表。

(import (scheme base)
  (liii check)
  (gfcode guard command find)
  (gfcode guard walk-ctx)
  (gfcode guard command rm)
)
(check-set-mode! 'report-failed)

(define (ref inv key) (cdr (assq key inv)))

(define (command-permissions command args ctx)
  (if (string=? command "rm") (rm-permissions (parse-rm args)) '()))

(define (permission-targets perms ctx) '())

(define (dw args) #f)

(define ctx (make-ctx "/ws"))

(define deps
  (list (cons 'command-permissions command-permissions) (cons 'permission-targets permission-targets)
    (cons 'make-ctx make-ctx) (cons 'ctx ctx) (cons 'set-unknown ctx-set-cwd-unknown!) (cons 'dynamic-word? dw)))

;; 只读 find：单条 invocation。
(let ((invs (find-walk '("." "-name" "*.scm") '("." "-name" "*.scm") deps)))
  (check (length invs) => 1)
  (check (ref (car invs) 'command) => "find"))

;; find -exec rm {} +：自身 + 内嵌 rm invocation。
(let ((invs (find-walk '("src" "-exec" "rm" "{}" "+") '("src" "-exec" "rm" "{}" "+") deps)))
  (check (length invs) => 2)
  (check (ref (list-ref invs 1) 'command) => "rm"))

(check-report)
