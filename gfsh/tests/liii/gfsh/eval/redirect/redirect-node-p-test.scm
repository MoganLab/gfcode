;; redirect-node-p
;; 判定节点是否为重定向包裹节点（sh-out/sh-append/sh-err/sh-in）。
;;
;; 语法
;; ----
;; (redirect-node? node)
;;
;; 参数
;; ----
;; node : any
;; 待判定的节点。
;;
;; 返回值
;; -----
;; boolean?
;; 节点为 (op target cmd) 形式的重定向包裹返回 #t，否则 #f。

(import (scheme base) (liii check) (liii gfsh eval redirect))

(check-set-mode! 'report-failed)

;; 各类重定向包裹
(check-true (redirect-node? '(sh-out "f" (echo "x"))))
(check-true (redirect-node? '(sh-append "f" (echo "x"))))
(check-true (redirect-node? '(sh-err "e" (echo "x"))))
(check-true (redirect-node? '(sh-in "i" (cat))))

;; 嵌套重定向包裹：外层仍是 redirect-node?
(check-true
  (redirect-node? '(sh-out "f" (sh-err "e" (echo "x"))))
) ;check-true

;; 非重定向节点返回 #f
(check-false (redirect-node? '(echo "x")))
(check-false (redirect-node? 'sh-out))
(check-false (redirect-node? '(sh-out "f")))
(check-false (redirect-node? '()))
(check-false (redirect-node? "not-a-node"))

;; 参数个数错误
(check-catch 'wrong-number-of-args (redirect-node?))
(check-catch 'wrong-number-of-args (redirect-node? '(echo) #f))

(check-report)
