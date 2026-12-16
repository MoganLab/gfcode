;; sh-tilde-head?
;; 判定命令头是否为可安全展开的波浪号节点（仅含字面串与 sh-tilde/sh-concat）。
;;
;; 语法
;; ----
;; (sh-tilde-head? op)
;;
;; 参数
;; ----
;; op : any?
;; 命令头节点（sh-stem 命令列表的 car）。
;;
;; 返回值
;; ----
;; boolean?
;; (sh-tilde) 与仅由字面串、sh-tilde、sh-concat 组成的 sh-concat 返回 #t；
;; symbol、字符串、含 sh-ref/sh-cmd 等动态成分的节点返回 #f。

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

(check (sh-tilde-head? '(sh-tilde)) => #t)
(check (sh-tilde-head? '(sh-concat (sh-tilde) "/bin/gf")) => #t)
;; 嵌套 sh-concat 与多段字面串
(check
  (sh-tilde-head? '(sh-concat (sh-concat (sh-tilde) "/bin") "/gf"))
  =>
  #t
) ;check
(check (sh-tilde-head? '(sh-concat (sh-tilde) "/a" "/b")) => #t)

;; 非波浪号头不命中
(check (sh-tilde-head? 'gf) => #f)
(check (sh-tilde-head? "gf") => #f)
(check (sh-tilde-head? '(sh-ref "CMD")) => #f)
(check (sh-tilde-head? '(sh-concat (sh-ref "BIN") "/gf")) => #f)
(check (sh-tilde-head? '(sh-concat (sh-tilde) "/" (sh-ref "BIN"))) => #f)
(check (sh-tilde-head? '(sh-cmd (echo "gf"))) => #f)

(check-report)
