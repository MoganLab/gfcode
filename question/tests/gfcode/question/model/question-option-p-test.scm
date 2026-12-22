;; question-option?
;; 判断对象是否为题目选项记录。
;;
;; 语法
;; ----
;; (question-option? obj)
;;
;; 参数
;; ----
;; obj
;; :
;; any
;; 待判断对象。
;;
;; 返回值
;; ----
;; boolean?
;; 是选项记录返回 #t，否则返回 #f。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(check-true (question-option? (make-question-option "v" "L" #f)))
(check-false (question-option? '(("value" . "v"))))
(check-false (question-option? #f))

(check-report)
