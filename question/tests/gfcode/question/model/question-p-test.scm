;; question?
;; 判断对象是否为题目记录。
;;
;; 语法
;; ----
;; (question? obj)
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
;; 是题目记录返回 #t，否则返回 #f。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(check-true (question? (make-question "i" "p" "l" #() #t)))
(check-false (question? '(("id" . "i"))))
(check-false (question? #f))

(check-report)
