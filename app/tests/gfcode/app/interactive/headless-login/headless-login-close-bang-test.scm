;; headless-login-close!
;; 表单退出时只执行一次资源释放，关闭后按键无效。
;;
;; 语法
;; ----
;; (headless-login-close! comp)
;;
;; 参数
;; ----
;; comp 为关闭或被替换的登录表单。
;;
;; 返回值
;; ----
;; 清除链接和输入，调用清理回调；重复关闭不会重复通知。
(import (scheme base)
  (liii check)
  (liii tui)
  (liii go)
  (gfcode app interactive headless-login)
) ;import
(check-set-mode! 'report-failed)

(define closed 0)

(define input (make-chan 1))

(define (unexpected . args)
  (error "inactive login callback")
) ;define

(define comp
  (make-headless-login "id"
    (lambda () "url")
    unexpected
    unexpected
    (lambda () (set! closed (+ 1 closed)) (chan-close! input))
    unexpected
  ) ;make-headless-login
) ;define
(headless-login-ready! comp)
(component-handle-input comp "pending")
(headless-login-close! comp)
(headless-login-close! comp)
(for-each (lambda (k) (component-handle-input comp k)) '(enter escape ctrl-y))
(check-true (chan-closed? input))
(check closed => 1)
(check-false (headless-login-url comp))

(check-report)
