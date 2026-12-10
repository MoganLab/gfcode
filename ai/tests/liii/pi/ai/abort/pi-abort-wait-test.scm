;; pi-abort-wait
;; 等待请求重试间隔；交互式中止可唤醒等待者。
;;
;; 语法
;; ----
;; (pi-abort-wait seconds)
;;
;; 参数
;; ----
;; seconds : 非负等待秒数。
;;
;; 返回值
;; ----
;; 未指定。收到信号时立即返回，中止状态保持为真。
(import (scheme base) (scheme time) (liii go) (liii check) (liii pi ai abort))
(check-set-mode! 'report-failed)
(let ((ch (make-chan 1)))
  (pi-abort-arm-chan! ch)
  (pi-abort-wait 0.01)
  (check (pi-aborted?) => #f)
  (chan-send! ch 'abort 0)
  (let ((t0 (current-jiffy)))
    (pi-abort-wait 2)
    (check-true (< (- (current-jiffy) t0) (jiffies-per-second)))
  ) ;let
  (check (pi-aborted?) => #t)
  (pi-abort-reset!)
) ;let

(check-report)
