;; headless-login-id
;; 读取后台事件与当前表单匹配所用的登录轮次。
;;
;; 语法
;; ----
;; (headless-login-id comp)
;;
;; 参数
;; ----
;; comp 为 make-headless-login 创建的组件。
;;
;; 返回值
;; ----
;; 返回构造时的轮次标识；更新链接和重填不会改变轮次。
(import (scheme base) (liii check) (gfcode app interactive headless-login))
(check-set-mode! 'report-failed)

(define (ignore . args)
  #f
) ;define

(define view
  (make-headless-login "first" (lambda () "url") ignore ignore ignore ignore)
) ;define
(check (headless-login-id view) => "first")
(headless-login-ready! view)
(headless-login-invalid! view)
(check (headless-login-id view) => "first")
(check (headless-login-id (make-headless-login "next" ignore ignore ignore ignore ignore)
       ) ;headless-login-id
  =>
  "next"
) ;check

(check-report)
