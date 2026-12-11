;; pi-completion-assoc-ref
;; 安全地从 %pi-app-completion alist 中按键取值。
;; 兼容非 pair 输入（#f 等）与键缺失两种情况，统一返回 #f，
;; 避免 (cdr (assoc k s)) 在 assoc 返回 #f 时 (cdr #f) 崩溃。
;;
;; 语法
;; ----
;; (pi-completion-assoc-ref s k) -> any
;;
;; 参数
;; ----
;; s : any
;; 通常是 %pi-app-completion 的值：补全请求 alist，或无补全时的 #f。
;;
;; k : any
;; 要查找的键（如 'menu、'context、'id）。
;;
;; 返回值
;; ----
;; any
;; 命中键时返回其 cdr；s 非 pair 或键缺失时返回 #f。

(import (scheme base) (liii check) (gfcode app interactive state))

(check-set-mode! 'report-failed)

;; 命中键：返回其值
(check (pi-completion-assoc-ref '((menu . m1) (context path "")) 'menu) => 'm1)
(check (pi-completion-assoc-ref '((menu . m1) (context path "")) 'context)
  =>
  '(path "")
) ;check

;; 键缺失：返回 #f
(check-false (pi-completion-assoc-ref '((context path "")) 'menu))
(check-false (pi-completion-assoc-ref '() 'menu))

;; 非 pair 输入（无补全状态）：返回 #f，不崩溃
(check-false (pi-completion-assoc-ref #f 'menu))
(check-false (pi-completion-assoc-ref 'editing 'menu))
(check-false (pi-completion-assoc-ref "not-alist" 'menu))

(check-report)
