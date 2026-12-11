;; browser-login-state-on-close
;; 取 browser-login 选择器被切走时执行的清理回调（清 selection 并关 cancel 通道）。
;; 由 %pi-app-active-selector-set! 在切换 active-selector 时调用。
;;
;; 语法
;; ----
;; (browser-login-state-on-close st) -> procedure?
;;
;; 参数
;; ----
;; st : browser-login-state?
;; 由 %make-browser-login-state 构造的实例。
;;
;; 返回值
;; ----
;; procedure?
;; 构造时传入的无参清理回调。

(import (scheme base) (liii check) (gfcode app interactive state))

(check-set-mode! 'report-failed)

;; 取回的正是构造时传入的过程，且可被调用
(let* ((called #f)
       (on-close (lambda () (set! called #t)))
       (st (%make-browser-login-state "id" on-close (lambda (l o) #f)))
      ) ;
  (check-true (procedure? (browser-login-state-on-close st)))
  (check (eq? (browser-login-state-on-close st) on-close) => #t)
  ((browser-login-state-on-close st))
  (check-true called)
) ;let*

(check-report)
