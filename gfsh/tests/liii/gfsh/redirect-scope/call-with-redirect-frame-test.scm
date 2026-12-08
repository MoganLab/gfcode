;; call-with-redirect-frame
;; 开启重定向作用域：入口截断覆盖写目标，执行 thunk，退出恢复栈。
;;
;; 语法
;; ----
;; (call-with-redirect-frame targets thunk)
;;
;; 参数
;; ----
;; targets : list? of redirect-entry?
;; 本层重定向引入的文件目标。
;; thunk : procedure?
;; 作用域内执行的过程（无参）。
;;
;; 返回值
;; -----
;; thunk 的返回值；退出作用域后 %redirect-frames 恢复进入前的状态。

(import (scheme base)
  (liii check)
  (liii gfsh redirect-scope)
  (liii gfsh redirect-entry)
) ;import

(check-set-mode! 'report-failed)

;; 作用域内 redirect-target-written? 可读到覆盖写目标的已落盘标志
(let ((code
        (call-with-redirect-frame (list (make-redirect-entry "out_a.txt" #t))
          (lambda () (check-true (redirect-target-written? "out_a.txt")) 42)
        ) ;call-with-redirect-frame
      ) ;code
     ) ;
  (check code => 42)
) ;let

;; 退出作用域后目标不再可见
(call-with-redirect-frame (list (make-redirect-entry "out_b.txt" #t))
  (lambda () #f)
) ;call-with-redirect-frame
(check-false (redirect-target-written? "out_b.txt"))

;; 追加写目标（written? #f）进入作用域后未落盘
(call-with-redirect-frame (list (make-redirect-entry "out_c.txt" #f))
  (lambda () (check-false (redirect-target-written? "out_c.txt")))
) ;call-with-redirect-frame

;; 参数个数错误
(check-catch 'wrong-number-of-args (call-with-redirect-frame '()))
(check-catch 'wrong-number-of-args
  (call-with-redirect-frame '() (lambda () #f) #f)
) ;check-catch

(check-report)
