;; make-redirect-entry
;; 构造一个重定向作用域栈帧条目。
;;
;; 语法
;; ----
;; (make-redirect-entry target written?)
;;
;; 参数
;; ----
;; target : string?
;; 重定向指向的文件路径。
;; written? : boolean?
;; 是否已落盘（覆盖写目标初值传 #t，追加写目标传 #f）。
;;
;; 返回值
;; -----
;; redirect-entry?
;; 一个新的重定向作用域栈帧条目实例，字段初值即传入参数。

(import (scheme base) (liii check) (liii gfsh redirect-entry))

(check-set-mode! 'report-failed)

;; 构造返回 redirect-entry?，字段初值即传入参数

(define e (make-redirect-entry "out.txt" #f))
(check-true (redirect-entry? e))
(check (redirect-entry-target e) => "out.txt")
(check (redirect-entry-written? e) => #f)

;; 覆盖写目标初值传 #t（truncate 等价"已落盘"）

(define t (make-redirect-entry "log.txt" #t))
(check-true (redirect-entry? t))
(check (redirect-entry-written? t) => #t)

;; 多实例各自独立，互不干扰

(define a (make-redirect-entry "a.txt" #f))

(define b (make-redirect-entry "b.txt" #t))
(redirect-entry-written?-set! a #t)
(check (redirect-entry-written? a) => #t)
(check (redirect-entry-written? b) => #t)
(check (redirect-entry-target a) => "a.txt")
(check (redirect-entry-target b) => "b.txt")

;; 构造器参数错误个数报 wrong-number-of-args
(check-catch 'wrong-number-of-args (make-redirect-entry))
(check-catch 'wrong-number-of-args (make-redirect-entry "x"))
(check-catch 'wrong-number-of-args (make-redirect-entry "x" #t #t))

(check-report)
