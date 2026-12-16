;; pi-file-mutation-acquire!
;; 按顺序向队列登记同文件修改 token。
;;
;; 语法
;; ----
;; (pi-file-mutation-acquire! queue key)
;;
;; 参数
;; ----
;; queue : mutation queue，由 pi-make-file-mutation-queue 创建。
;; key : string?。
;;
;; 返回值
;; ----
;; mutation token；首个 token 就绪，后续同 key token 等待。
;; queue 非队列对象或 key 非字符串时抛出 type-error。

(import (scheme base) (liii check) (liii pi code core tools mutation-queue))
(check-set-mode! 'report-failed)

(let ((queue (pi-make-file-mutation-queue)))
  (let ((a (pi-file-mutation-acquire! queue "x"))
        (b (pi-file-mutation-acquire! queue "x"))
       ) ;
    (check-true (pi-file-mutation-ready? a))
    (check-false (pi-file-mutation-ready? b))
  ) ;let
) ;let

(check-catch 'type-error (pi-file-mutation-acquire! #f "x"))
(check-catch 'type-error
  (pi-file-mutation-acquire! (pi-make-file-mutation-queue) #f)
) ;check-catch

(check-report)
