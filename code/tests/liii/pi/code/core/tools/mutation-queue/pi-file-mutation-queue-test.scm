;; 同文件修改 token 的登记、就绪与释放
;;
;; 语法
;; ----
;; (pi-file-mutation-acquire! key)
;; (pi-file-mutation-ready? token)
;; (pi-file-mutation-release! token)
;;
;; 参数
;; ----
;; key : string?，pi-file-mutation-key 生成的比较键。
;; token : mutation-token?，acquire 返回的不透明 token。
;;
;; 返回值
;; ----
;; acquire 返回 token；ready 返回布尔值；release 返回未指定值。
;; 同 key 按 FIFO 就绪，不同 key 互不影响；参数类型错误抛 type-error。

(import (scheme base) (liii check) (liii pi code core tools mutation-queue))
(check-set-mode! 'report-failed)

(pi-file-mutation-reset!)
(let ((a1 (pi-file-mutation-acquire! "a"))
      (a2 (pi-file-mutation-acquire! "a"))
      (b1 (pi-file-mutation-acquire! "b"))
     ) ;
  (check-true (pi-file-mutation-ready? a1))
  (check-false (pi-file-mutation-ready? a2))
  (check-true (pi-file-mutation-ready? b1))
  (pi-file-mutation-release! a1)
  (check-true (pi-file-mutation-ready? a2))
  (check-false (pi-file-mutation-ready? a1))
  (pi-file-mutation-release! a2)
  (check-false (pi-file-mutation-ready? a2))
  (pi-file-mutation-release! b1)
) ;let
(check-catch 'type-error (pi-file-mutation-acquire! #f))
(check-catch 'type-error (pi-file-mutation-ready? #f))
(check-catch 'type-error (pi-file-mutation-release! #f))
(pi-file-mutation-reset!)
(check-report)
