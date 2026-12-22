;; make-headless-login
;; 无图形化 OAuth 表单单独处理粘贴、遮掩、焦点、重填、复制链接与取消。
;;
;; 语法
;; ----
;; (make-headless-login id read-url! submit! cancel! close! copy!)
;;
;; 参数
;; ----
;; id 为登录轮次，read-url! 读取私有通道的授权链接，submit! 接收三个原值；
;; cancel! 请求关闭界面，close! 清理轮次资源，copy! 复制完整链接。
;;
;; 返回值
;; ----
;; 返回专用组件；无链接或缺少裸字段时不提交，提交后锁定直到校验失败或结束。
(import (scheme base)
  (liii check)
  (liii string)
  (liii tui)
  (liii tui component)
  (gfcode app interactive headless-login)
) ;import
(check-set-mode! 'report-failed)

(define url
  (string-append "https://example.test/oauth2-login.html?state="
    (make-string 90 #\a)
  ) ;string-append
) ;define

(define submissions '())

(define copied #f)

(define cancelled #f)

(define closed #f)

(define view
  (make-headless-login "round"
    (lambda () url)
    (lambda args (set! submissions (cons args submissions)) #t)
    (lambda () (set! cancelled #t))
    (lambda () (set! closed #t))
    (lambda (link) (set! copied link))
  ) ;make-headless-login
) ;define

(define (key! k)
  (component-handle-input view k)
) ;define

(define (paste! value)
  (key! (string-append "\x1b;[200~" value "\x1b;[201~"))
) ;define

(define (render)
  (string-join (component-render view 80) "\n")
) ;define

(define (cursor)
  (headless-login-cursor-position view 80)
) ;define
(check-true (headless-login? view))
(check (headless-login-id view) => "round")
(key! 'enter)
(check submissions => '())
(headless-login-ready! view)
(check (headless-login-url view) => url)
(check-true (string-contains? (string-join (component-render view 80) "") url))
(check-false (string-contains? (render) "若无法跳转"))
(key! 'ctrl-y)
(check copied => url)

(define initial (cursor))
(key! 'tab)
(check (car (cursor)) => (+ 1 (car initial)))
(paste! "private-code")
(key! 'enter)
(check submissions => '())
(check-false (string-contains? (render) "private-code"))
(check-true (string-contains? (render) "***"))
(key! 'tab)
(paste! "private-state")
(check-false (string-contains? (render) "private-state"))
(key! 'enter)
(key! 'enter)
(check submissions => '(("" "private-code" "private-state")))
(headless-login-invalid! view)
(check (cursor) => initial)
(check-false (string-contains? (render) "*"))
(check-true (string-contains? (render) "重新填写"))
(key! 'ctrl-z)
(paste! "malformed")
(key! 'tab)
(paste! "second-code")
(key! 'tab)
(paste! "second-state")
(key! 'enter)
(check (car submissions) => '("malformed" "second-code" "second-state"))
(headless-login-invalid! view)

(define large (string-append "gf1." (make-string 3000 #\a)))
(paste! large)
(check-false (string-contains? (render) "gf1.aaa"))
(check-true (< (cadr (cursor)) 80))
(key! 'enter)
(check (car submissions) => (list large "" ""))
(key! 'escape)
(check-true cancelled)
(headless-login-close! view)
(check-true closed)

(check-report)
