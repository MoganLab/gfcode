;; browser-login-state?
;; 判断对象是否为 <browser-login-state> record 实例（browser-login 选择器的
;; component-data 承载结构，由 %make-browser-login-state 构造）。
;;
;; 语法
;; ----
;; (browser-login-state? obj) -> boolean?
;;
;; 参数
;; ----
;; obj : any
;; 任意对象。
;;
;; 返回值
;; ----
;; boolean?
;; %make-browser-login-state 构造的实例为 #t，其余为 #f。

(import (scheme base) (liii check) (gfcode app interactive state))

(check-set-mode! 'report-failed)

(let ((st (%make-browser-login-state "id-1" (lambda () #f) (lambda (link opened?) #f))
      ) ;st
     ) ;
  (check-true (browser-login-state? st))
) ;let

;; 非 record 实例一律为 #f
(check-false (browser-login-state? "browser-login"))
(check-false (browser-login-state? 'browser-login))
(check-false (browser-login-state? '()))
(check-false (browser-login-state? #f))
(check-false (browser-login-state? 42))

(check-report)
