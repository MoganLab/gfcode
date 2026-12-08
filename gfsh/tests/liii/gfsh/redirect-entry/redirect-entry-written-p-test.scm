;; redirect-entry-written?
;; 读取重定向作用域栈帧条目是否已落盘。
;;
;; 语法
;; ----
;; (redirect-entry-written? entry)
;;
;; 参数
;; ----
;; entry : redirect-entry?
;; 由 make-redirect-entry 构造的条目实例。
;;
;; 返回值
;; -----
;; boolean?
;; 字段当前值（初值为构造时传入的 written?，覆盖写目标传 #t）。
;; 作用于非 redirect-entry? 对象时报 type-error。

(import (scheme base) (liii check) (liii gfsh redirect-entry))

(check-set-mode! 'report-failed)

;; 读出构造时的 written? 初值
(check (redirect-entry-written? (make-redirect-entry "x" #f)) => #f)
(check (redirect-entry-written? (make-redirect-entry "x" #t)) => #t)

;; 修改器更新后可读出新值

(define e (make-redirect-entry "x" #f))
(check (redirect-entry-written? e) => #f)
(redirect-entry-written?-set! e #t)
(check (redirect-entry-written? e) => #t)

;; 多实例互不干扰：改 a 不影响 b

(define a (make-redirect-entry "a" #f))

(define b (make-redirect-entry "b" #t))
(redirect-entry-written?-set! a #t)
(check (redirect-entry-written? a) => #t)
(check (redirect-entry-written? b) => #t)

;; 类型安全：作用于非条目对象报 type-error
(check-catch 'type-error (redirect-entry-written? 3))
(check-catch 'type-error (redirect-entry-written? "abc"))
(check-catch 'type-error (redirect-entry-written? '()))
(check-catch 'type-error (redirect-entry-written? (cons "x" #f)))

;; 参数个数错误
(check-catch 'wrong-number-of-args (redirect-entry-written?))
(check-catch 'wrong-number-of-args
  (redirect-entry-written? (make-redirect-entry "x" #f) #f)
) ;check-catch

(check-report)
