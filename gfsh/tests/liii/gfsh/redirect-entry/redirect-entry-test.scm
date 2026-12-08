;; redirect-entry
;; 重定向作用域栈的单帧条目：登记一个文件目标及其是否已落盘。
;;
;; 语法
;; ----
;; (make-redirect-entry target written?)
;; (redirect-entry? obj)
;; (redirect-entry-target entry)
;; (redirect-entry-written? entry)
;; (redirect-entry-written?-set! entry bool)
;;
;; 参数
;; ----
;; target : string?
;; 重定向指向的文件路径。
;; written? : boolean?
;; 是否已落盘（初值为覆盖写目标的 truncate?，命令实际写入后置 #t）。
;; entry : redirect-entry?
;; 由 make-redirect-entry 构造的条目实例。
;; obj : 任意
;; 谓词判断对象。
;;
;; 返回值
;; -----
;; make-redirect-entry 返回 redirect-entry?。
;; redirect-entry? 返回 boolean?。
;; redirect-entry-target 返回构造时传入的 target。
;; redirect-entry-written? 返回字段当前值。
;; redirect-entry-written?-set! 返回未指定值，副作用为修改字段。
;; accessor / 修改器作用于非 redirect-entry? 对象时报 type-error。

(import (scheme base) (liii check) (liii gfsh redirect-entry))

(check-set-mode! 'report-failed)

;; 构造与谓词
(define e (make-redirect-entry "out.txt" #f))
(check-true (redirect-entry? e))
;; 谓词对非条目对象返回 #f
(check-false (redirect-entry? 3))
(check-false (redirect-entry? "abc"))
(check-false (redirect-entry? '()))
(check-false (redirect-entry? (cons "out.txt" #f)))
(check-false (redirect-entry? (vector)))

;; 访问器读出构造时的初值
(check (redirect-entry-target e) => "out.txt")
(check (redirect-entry-written? e) => #f)

;; 修改器更新 written? 字段，再次访问可见
(redirect-entry-written?-set! e #t)
(check (redirect-entry-written? e) => #t)

;; 覆盖写目标初值为 #t（truncate 等价"已落盘"）
(define t (make-redirect-entry "log.txt" #t))
(check (redirect-entry-written? t) => #t)

;; 多实例互不干扰
(define a (make-redirect-entry "a.txt" #f))
(define b (make-redirect-entry "b.txt" #t))
(redirect-entry-written?-set! a #t)
(check (redirect-entry-written? a) => #t)
(check (redirect-entry-written? b) => #t)
(check (redirect-entry-target a) => "a.txt")
(check (redirect-entry-target b) => "b.txt")

;; accessor 作用于非条目对象报 type-error
(check-catch 'type-error (redirect-entry-target 3))
(check-catch 'type-error (redirect-entry-target "abc"))
(check-catch 'type-error (redirect-entry-target (cons "x" #f)))
;; 修改器作用于非条目对象报 type-error
(check-catch 'type-error (redirect-entry-written?-set! 3 #t))
(check-catch 'type-error (redirect-entry-written?-set! (cons "x" #f) #t))

;; 类型安全：与普通点对区分，不再误判 (target . written?) 为条目
(check-false (redirect-entry? (cons "out.txt" #t)))

(check-report)
