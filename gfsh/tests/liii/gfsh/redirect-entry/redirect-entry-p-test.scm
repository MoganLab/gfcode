;; redirect-entry?
;; 判断对象是否为重定向作用域栈帧条目（redirect-entry）。
;;
;; 语法
;; ----
;; (redirect-entry? obj)
;;
;; 参数
;; ----
;; obj : 任意
;; 待判断的对象。
;;
;; 返回值
;; -----
;; boolean?
;; obj 为 make-redirect-entry 构造的实例返回 #t，否则 #f。
;; 与普通点对区分：不再把 (target . written?) 误判为条目。

(import (scheme base) (liii check) (liii gfsh redirect-entry))

(check-set-mode! 'report-failed)

;; 实例判定
(check-true (redirect-entry? (make-redirect-entry "x" #f)))
(check-true (redirect-entry? (make-redirect-entry "y" #t)))

;; 非条目对象返回 #f
(check-false (redirect-entry? 3))
(check-false (redirect-entry? "abc"))
(check-false (redirect-entry? '()))
(check-false (redirect-entry? (vector)))
(check-false (redirect-entry? (cons "out.txt" #f)))
(check-false (redirect-entry? (cons "out.txt" #t)))
(check-false (redirect-entry? '(out.txt . #f)))

;; 跨类型谓词：不误判其他 record（这里用点对代表非本类型对象）
(check-false (redirect-entry? (list 1 2 3)))

(check-report)
