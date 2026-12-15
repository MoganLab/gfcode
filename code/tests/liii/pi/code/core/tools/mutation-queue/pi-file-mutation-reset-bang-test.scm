;; pi-file-mutation-reset!
;; 清空全部修改队列，供测试隔离。
;;
;; 语法
;; ----
;; (pi-file-mutation-reset!)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 未指定；清空后新 token 立即就绪。

(import (scheme base) (liii check) (liii pi code core tools mutation-queue))
(check-set-mode! 'report-failed)
(pi-file-mutation-acquire! "reset")
(pi-file-mutation-reset!)
(let ((token (pi-file-mutation-acquire! "reset")))
  (check-true (pi-file-mutation-ready? token))
  (pi-file-mutation-reset!)
) ;let

(check-report)
