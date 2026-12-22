;; headless-login-invalid!
;; 本地校验失败后清除三项输入和撤销记录，让同一轮可以重试。
;;
;; 语法
;; ----
;; (headless-login-invalid! comp)
;;
;; 参数
;; ----
;; comp 为等待校验结果的无图形化登录表单。
;;
;; 返回值
;; ----
;; 恢复回执框焦点，保留本轮链接并解除提交锁。
(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive headless-login)
) ;import
(check-set-mode! 'report-failed)

(define attempts '())

(define (ignore . args)
  #f
) ;define

(define comp
  (make-headless-login "id"
    (lambda () "url")
    (lambda fields (set! attempts (cons fields attempts)) #t)
    ignore
    ignore
    ignore
  ) ;make-headless-login
) ;define

(define (keys! keys)
  (for-each (lambda (k) (component-handle-input comp k)) keys)
) ;define
(headless-login-ready! comp)
(keys! '("bad" tab "old" tab "wrong" enter enter))
(check (length attempts) => 1)
(headless-login-invalid! comp)
(check (headless-login-url comp) => "url")
(keys! '(ctrl-z tab ctrl-z "new" tab ctrl-z "correct" enter))
(check attempts => '(("" "new" "correct") ("bad" "old" "wrong")))

(check-report)
