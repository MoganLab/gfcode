;; review-auto-request-isolate
;; 获取自动审查请求的只读隔离窗口过程。
;;
;; 语法
;; ----
;; (review-auto-request-isolate r)
;;
;; 参数
;; ----
;; r : review-auto-request
;;
;; 返回值
;; ----
;; procedure

(import (liii check) (liii pi code core extension-result))

(check-set-mode! 'report-failed)

(let ((iso (lambda (t) (t))))
  (check (review-auto-request-isolate (make-review-auto-request '() '() '() iso #f))
    =>
    iso
  ) ;check
) ;let

(check-report)
