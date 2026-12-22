;; question-answer?
;; 判断对象是否为答案记录。
;;
;; 语法
;; ----
;; (question-answer? obj)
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
;; 是答案记录返回 #t，否则返回 #f。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(check-true (question-answer? (make-question-answer "i" "v" "l" #t #f)))
(check-false (question-answer? '(("id" . "i"))))
(check-false (question-answer? #f))

(check-report)
