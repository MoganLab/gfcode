;; pi-make-file-mutation-queue
;; 创建批次内同文件修改的互斥队列对象。
;;
;; 语法
;; ----
;; (pi-make-file-mutation-queue)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 新的空队列对象；空队列上 acquire 的 token 立即就绪。
;; 不同队列对象互相隔离，同 key 的 token 互不阻塞。

(import (scheme base) (liii check) (liii pi code core tools mutation-queue))
(check-set-mode! 'report-failed)

(let ((queue (pi-make-file-mutation-queue)))
  (check-true (pi-file-mutation-ready? (pi-file-mutation-acquire! queue "solo")))
) ;let

(let ((queue-a (pi-make-file-mutation-queue))
      (queue-b (pi-make-file-mutation-queue))
     ) ;
  (let ((a (pi-file-mutation-acquire! queue-a "same"))
        (b (pi-file-mutation-acquire! queue-b "same"))
       ) ;
    (check-true (pi-file-mutation-ready? a))
    (check-true (pi-file-mutation-ready? b))
    (pi-file-mutation-release! a)
    (check-true (pi-file-mutation-ready? b))
  ) ;let
) ;let

(check-report)
