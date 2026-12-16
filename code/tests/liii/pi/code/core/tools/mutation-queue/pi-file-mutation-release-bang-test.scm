;; pi-file-mutation-release!
;; 释放完成或中止的修改 token，使后续 token 就绪。
;;
;; 语法
;; ----
;; (pi-file-mutation-release! token)
;;
;; 参数
;; ----
;; token : mutation token。
;;
;; 返回值
;; ----
;; 未指定；重复释放安全，非 token 输入抛 type-error。

(import (scheme base) (liii check) (liii pi code core tools mutation-queue))
(check-set-mode! 'report-failed)

(let ((queue (pi-make-file-mutation-queue)))
  (let ((a (pi-file-mutation-acquire! queue "release"))
        (b (pi-file-mutation-acquire! queue "release"))
       ) ;
    (pi-file-mutation-release! a)
    (check-true (pi-file-mutation-ready? b))
    (pi-file-mutation-release! b)
    (pi-file-mutation-release! b)
  ) ;let
) ;let
(check-catch 'type-error (pi-file-mutation-release! #f))

(check-report)
