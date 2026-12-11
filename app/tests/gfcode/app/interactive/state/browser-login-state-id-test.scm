;; browser-login-state-id
;; 取 browser-login 选择器状态的会话 id（用于匹配 browser_login 事件）。
;;
;; 语法
;; ----
;; (browser-login-state-id st) -> any
;;
;; 参数
;; ----
;; st : browser-login-state?
;; 由 %make-browser-login-state 构造的实例。
;;
;; 返回值
;; ----
;; any
;; 构造时传入的 id 值（通常为 uuid 字符串）。

(import (scheme base) (liii check) (gfcode app interactive state))

(check-set-mode! 'report-failed)

(let ((st (%make-browser-login-state "abc-123" (lambda () #f) (lambda (l o) #f))))
  (check (browser-login-state-id st) => "abc-123")
) ;let

;; 不同 id 均可原样取回
(let ((st (%make-browser-login-state 'sym-id (lambda () #f) (lambda (l o) #f))))
  (check (browser-login-state-id st) => 'sym-id)
) ;let

(check-report)
