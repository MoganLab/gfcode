;; review-auto-request?
;; 判断对象是否为自动审查修复请求。
;;
;; 语法
;; ----
;; (review-auto-request? obj)
;;
;; 参数
;; ----
;; obj : any
;;
;; 返回值
;; ----
;; boolean?

(import (liii check) (liii pi code core extension-result))

(check-set-mode! 'report-failed)

(check (review-auto-request? (make-review-auto-request '() '() '() #f #f))
  =>
  #t
) ;check
(check (review-auto-request? '()) => #f)
(check (review-auto-request? (make-review-error "x")) => #f)

(check-report)
