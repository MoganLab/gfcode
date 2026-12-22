;; review-auto-request-runner
;; 获取自动审查请求携带的执行过程。
;;
;; 语法
;; ----
;; (review-auto-request-runner r)
;;
;; 参数
;; ----
;; r : review-auto-request
;;
;; 返回值
;; ----
;; procedure?

(import (liii check) (liii pi code core extension-result))

(check-set-mode! 'report-failed)

(let ((run (lambda (a b c) 42)))
  (check (review-auto-request-runner (make-review-auto-request '() '() '() #f run))
    =>
    run
  ) ;check
) ;let

(check-report)
