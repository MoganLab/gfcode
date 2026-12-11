;; dismiss-questionnaire!
;; 关闭与请求匹配的提问组件。
;;
;; 语法
;; ----
;; (dismiss-questionnaire! app id)
;;
;; 参数
;; ----
;; id：请求标识；#f 表示终端关闭。
;;
;; 返回值
;; ----
;; 旧请求结束不影响当前组件；关闭时返回取消结果并恢复输入。
(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive questionnaire)
) ;import
(check-set-mode! 'report-failed)
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
      (reply (make-chan 1))
     ) ;
  (handle-questionnaire! app "current" reply #())
  (dismiss-questionnaire! app "stale")
  (check (chan-try-recv! reply 'waiting) => 'waiting)
  (dismiss-questionnaire! app #f)
  (check (chan-try-recv! reply 'waiting) => '("current" #f))
  (check (pi-app-active-selector app) => #f)
) ;let

(check-report)
