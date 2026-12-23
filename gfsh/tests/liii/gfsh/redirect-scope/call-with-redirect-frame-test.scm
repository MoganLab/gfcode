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
  (liii path)
  (liii tempfile)
  (liii gfsh redirect-scope)
  (liii gfsh redirect-entry)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (let ((out-a (path->string (path-join dir "out_a.txt")))
          (out-b (path->string (path-join dir "out_b.txt")))
          (out-c (path->string (path-join dir "out_c.txt")))
         ) ;
      ;; 作用域内 redirect-target-written? 可读到覆盖写目标的已落盘标志
      (check
        (call-with-redirect-frame (list (make-redirect-entry out-a #t))
          (lambda () (check-true (redirect-target-written? out-a)) 42)
        ) ;call-with-redirect-frame
        =>
        42
      ) ;check

      ;; 退出作用域后目标不再可见
      (call-with-redirect-frame (list (make-redirect-entry out-b #t)) (lambda () #f))
      (check-false (redirect-target-written? out-b))

      ;; 追加写目标（written? #f）进入作用域后未落盘
      (call-with-redirect-frame (list (make-redirect-entry out-c #f))
        (lambda () (check-false (redirect-target-written? out-c)))
      ) ;call-with-redirect-frame
    ) ;let
  ) ;lambda
) ;with-temp-dir

;; 参数个数错误
(check-catch 'wrong-number-of-args (call-with-redirect-frame '()))
(check-catch 'wrong-number-of-args
  (call-with-redirect-frame '() (lambda () #f) #f)
) ;check-catch

(check-report)
