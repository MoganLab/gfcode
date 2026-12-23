;; redirect-target-written-p
;; 查询目标在当前作用域内是否已落盘（只看声明它的最内层帧）。
;;
;; 语法
;; ----
;; (redirect-target-written? target)
;;
;; 参数
;; ----
;; target : string?
;; 文件目标路径。
;;
;; 返回值
;; -----
;; 已落盘返回 #t；未声明或未落盘返回 #f。

(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (liii gfsh redirect-scope)
  (liii gfsh redirect-entry)
) ;import

(check-set-mode! 'report-failed)

;; 无任何作用域时返回 #f
(check-false (redirect-target-written? "no_frame.txt"))

(with-temp-dir
  (lambda (dir)
    (let ((trunc-f (path->string (path-join dir "trunc.txt")))
          (app-f (path->string (path-join dir "app.txt")))
          (a-f (path->string (path-join dir "a.txt")))
          (other-f (path->string (path-join dir "other.txt")))
         ) ;
      ;; 声明为覆盖写（#t）的目标已落盘
      (call-with-redirect-frame (list (make-redirect-entry trunc-f #t))
        (lambda () (check-true (redirect-target-written? trunc-f)))
      ) ;call-with-redirect-frame

      ;; 声明为追加写（#f）的目标未落盘
      (call-with-redirect-frame (list (make-redirect-entry app-f #f))
        (lambda () (check-false (redirect-target-written? app-f)))
      ) ;call-with-redirect-frame

      ;; 未声明的目标返回 #f（即使在作用域内）
      (call-with-redirect-frame (list (make-redirect-entry a-f #t))
        (lambda () (check-false (redirect-target-written? other-f)))
      ) ;call-with-redirect-frame
    ) ;let
  ) ;lambda
) ;with-temp-dir

;; 参数个数错误
(check-catch 'wrong-number-of-args (redirect-target-written?))
(check-catch 'wrong-number-of-args (redirect-target-written? "x" #f))

(check-report)
