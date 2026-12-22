;; headless-login-ready!
;; 收到就绪通知后从登录专用通道取一次链接。
;;
;; 语法
;; ----
;; (headless-login-ready! comp)
;;
;; 参数
;; ----
;; comp 为等待后台准备的登录组件。
;;
;; 返回值
;; ----
;; 更新组件并允许用户输入，重复或迟到的就绪通知不再读取链接。
(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive headless-login)
) ;import
(check-set-mode! 'report-failed)

(define links (make-chan 1))

(define (ignore . args)
  #f
) ;define

(define comp
  (make-headless-login "id"
    (lambda () (chan-try-recv! links))
    ignore
    ignore
    ignore
    ignore
  ) ;make-headless-login
) ;define
(chan-send! links "first" 100)
(headless-login-ready! comp)
(check (headless-login-url comp) => "first")
(chan-send! links "late" 100)
(headless-login-ready! comp)
(check (headless-login-url comp) => "first")
(headless-login-close! comp)
(headless-login-ready! comp)
(check-false (headless-login-url comp))
(check (chan-try-recv! links) => "late")
(chan-close! links)

(check-report)
