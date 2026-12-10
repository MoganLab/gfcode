;; pi-stream-post
;; 发送流式 POST 请求，交互模式可主动关闭在途连接。
;;
;; 语法
;; ----
;; (pi-stream-post url data headers proxy cb progress timeout idle)
;;
;; 参数
;; ----
;; URL、请求体、请求头、代理、块回调、进度回调、总超时和空闲超时。
;;
;; 返回值
;; ----
;; HTTP 响应；请求前已中止时返回空列表，不触发请求或回调。

(import (scheme base)
  (liii check)
  (liii go)
  (liii pi ai abort)
  (liii pi ai interruptible-http)
) ;import
(check-set-mode! 'report-failed)
(let ((ch (make-chan 1)) (called? #f))
  (pi-abort-arm-chan! ch)
  (chan-send! ch 'abort 0)
  (check (pi-stream-post "invalid-url"
           ""
           '()
           '()
           (lambda args (set! called? #t))
           (lambda args (set! called? #t))
           1
           1
         ) ;pi-stream-post
    =>
    '()
  ) ;check
  (check called? => #f)
  (pi-abort-reset!)
) ;let

(check-report)
