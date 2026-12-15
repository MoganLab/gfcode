;; pi-file-mutation-acquire!
;; 按顺序登记同文件修改 token。
;;
;; 语法
;; ----
;; (pi-file-mutation-acquire! key)
;;
;; 参数
;; ----
;; key : string?。
;;
;; 返回值
;; ----
;; mutation token；首个 token 就绪，后续同 key token 等待。

(import (scheme base) (liii check) (liii pi code core tools mutation-queue))
(check-set-mode! 'report-failed)
(pi-file-mutation-reset!)
(let ((a (pi-file-mutation-acquire! "x")) (b (pi-file-mutation-acquire! "x")))
  (check-true (pi-file-mutation-ready? a))
  (check-false (pi-file-mutation-ready? b))
  (pi-file-mutation-reset!)
) ;let

(check-report)
