;; review-fix-progress?
;; 判断值是否为已解析的 Fix 进度记录。
;;
;; 语法
;; ----
;; (review-fix-progress? value)
;;
;; 参数
;; ----
;; value : any
;; 待判断的值。
;;
;; 返回值
;; ----
;; boolean
;; 是 review-fix-parse-progress 解析出的进度记录返回 #t，否则返回 #f。

(import (scheme base) (liii check) (gfcode code-review fix-state))
(check-set-mode! 'report-failed)

(define ps (review-fix-parse-progress "[FIX:3:START]"))
(check (review-fix-progress? (car ps)) => #t)
(check (review-fix-progress? 'start) => #f)
(check (review-fix-progress? '(3 . start)) => #f)
(check (review-fix-progress? #f) => #f)

(check-report)
