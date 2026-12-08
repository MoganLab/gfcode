;; redirect-entry-written?-set!
;; 标记重定向作用域栈帧条目已落盘。
;;
;; 语法
;; ----
;; (redirect-entry-written?-set! entry bool)
;;
;; 参数
;; ----
;; entry : redirect-entry?
;; 由 make-redirect-entry 构造的条目实例。
;; bool : boolean?
;; 新的 written? 字段值。
;;
;; 返回值
;; -----
;; unspecified
;; 副作用为修改 entry 的 written? 字段；其后 redirect-entry-written? 读出新值。
;; 作用于非 redirect-entry? 对象时报 type-error。

(import (scheme base) (liii check) (liii gfsh redirect-entry))

(check-set-mode! 'report-failed)

;; 修改器更新字段，再次访问可见

(define e (make-redirect-entry "x" #f))
(redirect-entry-written?-set! e #t)
(check (redirect-entry-written? e) => #t)

;; #f 也可写入（撤销落盘标记，虽语义上一般不这样用）
(redirect-entry-written?-set! e #f)
(check (redirect-entry-written? e) => #f)

;; 修改 target 不受影响
(redirect-entry-written?-set! e #t)
(check (redirect-entry-target e) => "x")

;; 多实例互不干扰

(define a (make-redirect-entry "a" #f))

(define b (make-redirect-entry "b" #t))
(redirect-entry-written?-set! a #t)
(check (redirect-entry-written? a) => #t)
(check (redirect-entry-written? b) => #t)
(redirect-entry-written?-set! b #f)
(check (redirect-entry-written? b) => #f)
(check (redirect-entry-written? a) => #t)

;; 类型安全：作用于非条目对象报 type-error
(check-catch 'type-error (redirect-entry-written?-set! 3 #t))
(check-catch 'type-error (redirect-entry-written?-set! "abc" #t))
(check-catch 'type-error (redirect-entry-written?-set! '() #t))
(check-catch 'type-error (redirect-entry-written?-set! (cons "x" #f) #t))

;; 参数个数错误
(check-catch 'wrong-number-of-args
  (redirect-entry-written?-set! (make-redirect-entry "x" #f))
) ;check-catch
(check-catch 'wrong-number-of-args
  (redirect-entry-written?-set! (make-redirect-entry "x" #f) #t #t)
) ;check-catch
(check-catch 'wrong-number-of-args (redirect-entry-written?-set!))

(check-report)
