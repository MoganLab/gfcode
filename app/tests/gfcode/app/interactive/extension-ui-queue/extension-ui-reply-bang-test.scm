;; extension-ui-reply!
;; 向单次 UI 请求回传结果，中止后不再写入已关闭的通道。
;;
;; 语法
;; ----
;; (extension-ui-reply! answers value [timeout-ms])
;;
;; 参数
;; ----
;; answers : 回答通道；value : 用户回答；timeout-ms : 最长等待毫秒数，默认 1000。
;;
;; 返回值
;; ----
;; 成功发送返回 #t，超时或通道已关闭返回 #f。
(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-queue)
) ;import
(check-set-mode! 'report-failed)
(let ((reply (make-chan 1)))
  (check (extension-ui-reply! reply #f) => #t)
  (check (extension-ui-reply! reply #t 0) => #f)
  (check (chan-try-recv! reply 'missing) => #f)
  (chan-close! reply)
  (check (extension-ui-reply! reply #t) => #f)
) ;let

(check-report)
