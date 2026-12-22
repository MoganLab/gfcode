;; headless-login-url
;; 获取本轮授权链接，供显示和复制使用。
;;
;; 语法
;; ----
;; (headless-login-url comp)
;;
;; 参数
;; ----
;; comp 为无图形化登录组件。
;;
;; 返回值
;; ----
;; 就绪后返回未经截断的链接，准备中与关闭后返回 #f。
(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive headless-login)
) ;import
(check-set-mode! 'report-failed)

(define url (string-append "https://example.org/?state=" (make-string 100 #\a)))

(define (ignore . args)
  #f
) ;define

(define comp
  (make-headless-login "id" (lambda () url) ignore ignore ignore ignore)
) ;define
(check-false (headless-login-url comp))
(headless-login-ready! comp)
(component-render comp 40)
(check (headless-login-url comp) => url)
(headless-login-close! comp)
(check-false (headless-login-url comp))

(check-report)
