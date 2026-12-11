;; browser-login-state-on-url
;; 取 browser-login 选择器的 URL 更新回调（收到 browser_login waiting 事件时
;; 由 %browser-login-event! 调用，传入 url 与 opened? 更新视图）。
;;
;; 语法
;; ----
;; (browser-login-state-on-url st) -> procedure?
;;
;; 参数
;; ----
;; st : browser-login-state?
;; 由 %make-browser-login-state 构造的实例。
;;
;; 返回值
;; ----
;; procedure?
;; 构造时传入的 (lambda (link opened?) ...) 回调。

(import (scheme base) (liii check) (gfcode app interactive state))

(check-set-mode! 'report-failed)

;; 取回的正是构造时传入的过程，且可按契约调用
(let* ((captured #f)
       (on-url (lambda (link opened?) (set! captured (list link opened?))))
       (st (%make-browser-login-state "id" (lambda () #f) on-url))
      ) ;
  (check-true (procedure? (browser-login-state-on-url st)))
  (check (eq? (browser-login-state-on-url st) on-url) => #t)
  ((browser-login-state-on-url st) "https://x.example" #f)
  (check captured => '("https://x.example" #f))
) ;let*

(check-report)
