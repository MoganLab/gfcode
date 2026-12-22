;; make-review-auto-request
;; 构造交互式自动审查与修复请求记录。
;;
;; 语法
;; ----
;; (make-review-auto-request parsed config review-config isolate runner)
;;
;; 参数
;; ----
;; parsed, config, review-config, isolate, runner : any
;; 分别为基础参数、修复配置、审查配置、隔离窗口与执行过程。
;;
;; 返回值
;; ----
;; review-auto-request
;; 各字段可通过对应访问器读取。

(import (liii check) (liii pi code core extension-result))

(check-set-mode! 'report-failed)

(let* ((iso (lambda (t) (t)))
       (run (lambda args #f))
       (r (make-review-auto-request '((code-review . #t)) '((a . 1)) '((b . 2)) iso run)
       ) ;r
      ) ;
  (check (review-auto-request? r) => #t)
  (check (review-auto-request-parsed r) => '((code-review . #t)))
  (check (review-auto-request-config r) => '((a . 1)))
  (check (review-auto-request-review-config r) => '((b . 2)))
  (check (review-auto-request-isolate r) => iso)
  (check (review-auto-request-runner r) => run)
  (check (review-result? r) => #t)
  (check (review-result-status r) => 'auto-request)
) ;let*

(check-report)
