;; headless-login?
;; 判断对象是否是无图形化 OAuth 登录表单。
;;
;; 语法
;; ----
;; (headless-login? obj)
;;
;; 参数
;; ----
;; obj 是任意对象，可为未挂载选择器时的 #f。
;;
;; 返回值
;; ----
;; 仅对专用登录组件返回 #t。
(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive headless-login)
) ;import
(check-set-mode! 'report-failed)

(define (ignore . args)
  #f
) ;define
(check-true (headless-login? (make-headless-login "id" ignore ignore ignore ignore ignore))
) ;check-true
(check-false (headless-login? (make-text-input)))
(check-false (headless-login? #f))
(check-false (headless-login? '(headless-login)))

(check-report)
