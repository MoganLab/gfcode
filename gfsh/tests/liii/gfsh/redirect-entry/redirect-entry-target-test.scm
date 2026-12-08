;; redirect-entry-target
;; 读取重定向作用域栈帧条目的文件目标。
;;
;; 语法
;; ----
;; (redirect-entry-target entry)
;;
;; 参数
;; ----
;; entry : redirect-entry?
;; 由 make-redirect-entry 构造的条目实例。
;;
;; 返回值
;; -----
;; string?
;; 构造时传入的 target。
;; 作用于非 redirect-entry? 对象时报 type-error。

(import (scheme base) (liii check) (liii gfsh redirect-entry))

(check-set-mode! 'report-failed)

;; 读出构造时的 target
(check (redirect-entry-target (make-redirect-entry "out.txt" #f)) => "out.txt")
(check (redirect-entry-target (make-redirect-entry "log.txt" #t)) => "log.txt")
(check (redirect-entry-target (make-redirect-entry "/dev/null" #f))
  =>
  "/dev/null"
) ;check

;; 不同实例的 target 各自独立

(define a (make-redirect-entry "a.txt" #f))

(define b (make-redirect-entry "b.txt" #t))
(check (redirect-entry-target a) => "a.txt")
(check (redirect-entry-target b) => "b.txt")

;; 修改 written? 不影响 target
(redirect-entry-written?-set! a #t)
(check (redirect-entry-target a) => "a.txt")

;; 类型安全：作用于非条目对象报 type-error
(check-catch 'type-error (redirect-entry-target 3))
(check-catch 'type-error (redirect-entry-target "abc"))
(check-catch 'type-error (redirect-entry-target '()))
(check-catch 'type-error (redirect-entry-target (cons "x" #f)))
(check-catch 'type-error (redirect-entry-target (vector)))

;; 参数个数错误
(check-catch 'wrong-number-of-args (redirect-entry-target))
(check-catch 'wrong-number-of-args
  (redirect-entry-target (make-redirect-entry "x" #f) #f)
) ;check-catch

(check-report)
