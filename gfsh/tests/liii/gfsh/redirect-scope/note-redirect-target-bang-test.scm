;; note-redirect-target-bang
;; 登记目标已落盘（只标记声明它的最内层帧）。
;;
;; 语法
;; ----
;; (note-redirect-target! target)
;;
;; 参数
;; ----
;; target : string?
;; 文件目标路径。
;;
;; 返回值
;; -----
;; 无返回值；就地修改声明该目标的最内层帧的 written? 字段为 #t。

(import (scheme base)
  (liii check)
  (liii gfsh redirect-scope)
  (liii gfsh redirect-entry)
) ;import

(check-set-mode! 'report-failed)

;; 追加写目标（#f）登记后变 #t
(call-with-redirect-frame (list (make-redirect-entry "app.txt" #f))
  (lambda ()
    (check-false (redirect-target-written? "app.txt"))
    (note-redirect-target! "app.txt")
    (check-true (redirect-target-written? "app.txt"))
  ) ;lambda
) ;call-with-redirect-frame

;; 未声明的目标登记无效（不抛错，无副作用）
(call-with-redirect-frame (list (make-redirect-entry "a.txt" #t))
  (lambda ()
    (note-redirect-target! "not_declared.txt")
    (check-false (redirect-target-written? "not_declared.txt"))
  ) ;lambda
) ;call-with-redirect-frame

;; 参数个数错误
(check-catch 'wrong-number-of-args (note-redirect-target!))
(check-catch 'wrong-number-of-args (note-redirect-target! "x" #f))

(check-report)
