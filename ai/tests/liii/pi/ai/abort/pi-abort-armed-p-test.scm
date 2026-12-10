;; pi-abort-armed?
;; 判断当前请求是否使用可中止的交互通道。
;;
;; 语法
;; ----
;; (pi-abort-armed?)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 布尔值。已绑定通道时为真，不消费中止信号。

(import (scheme base) (liii check) (liii go) (liii pi ai abort))
(check-set-mode! 'report-failed)
(let ((ch (make-chan 1)))
  (pi-abort-reset!)
  (check (pi-abort-armed?) => #f)
  (pi-abort-arm-chan! ch)
  (chan-send! ch 'abort 0)
  (check (pi-abort-armed?) => #t)
  (check (pi-aborted?) => #t)
  (pi-abort-reset!)
  (check (pi-abort-armed?) => #f)
) ;let

(check-report)
