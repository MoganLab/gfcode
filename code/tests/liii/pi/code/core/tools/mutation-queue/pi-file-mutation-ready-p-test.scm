;; pi-file-mutation-ready?
;; 判断修改 token 是否为同 key 队首。
;;
;; 语法
;; ----
;; (pi-file-mutation-ready? token)
;;
;; 参数
;; ----
;; token : mutation token。
;;
;; 返回值
;; ----
;; boolean?；非 token 输入抛 type-error。

(import (scheme base) (liii check) (liii pi code core tools mutation-queue))
(check-set-mode! 'report-failed)
(pi-file-mutation-reset!)
(let ((a (pi-file-mutation-acquire! "ready")))
  (check-true (pi-file-mutation-ready? a))
  (pi-file-mutation-release! a)
  (check-false (pi-file-mutation-ready? a))
) ;let
(check-catch 'type-error (pi-file-mutation-ready? #f))

(check-report)
