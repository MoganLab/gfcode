;; %pi-app-clear-highlight-dirty!
;; 清除当前 diff 轮次的待提交高亮标记。
;;
;; 语法
;; ----
;; (%pi-app-clear-highlight-dirty! app)
;;
;; 参数
;; ----
;; app：使用虚拟终端的应用实例。
;;
;; 返回值
;; ------
;; 有活动 diff 轮次时将其 dirty 标记置为 #f，不主动扫描或投递请求；
;; 没有活动 diff 轮次时安全返回，不抛异常。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-diff)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(define app
  (make-pi-app
    :terminal     (make-virtual-terminal 80 24)
    :handler      (lambda args #f)
    :bash-handler (lambda args #f)
  ) ;make-pi-app
) ;define

(%pi-app-clear-highlight-dirty! app)
(check-false (%pi-app-highlight-dirty? app))

(do ((i 0 (+ i 1)))
  ((= i 16))
  (chan-try-send! (%pi-app-display-jobs app) i)
) ;do
(chan-send! (pi-app-event-chan app) '(run_started 1) 100)
(chan-send! (pi-app-event-chan app)
  '(tool_execution_start "w1" "write" (("path" . "a.scm")))
  100
) ;chan-send!
(chan-send! (pi-app-event-chan app)
  '(tool_execution_end "w1" "write" (("path" . "a.scm")) #f "Saved")
  100
) ;chan-send!
(chan-send! (pi-app-event-chan app)
  '(diff_result 1 "w1" "a.scm" "+line\n" 1 0 1)
  100
) ;chan-send!
(pi-app-poll-events! app)
(check-true (%pi-app-highlight-dirty? app))

(%pi-app-clear-highlight-dirty! app)
(check-false (%pi-app-highlight-dirty? app))
(%pi-app-clear-highlight-dirty! app)
(check-false (%pi-app-highlight-dirty? app))
(do ((i 0 (+ i 1)))
  ((= i 16))
  (check (chan-try-recv! (%pi-app-display-jobs app) #f) => i)
) ;do
(check (chan-try-recv! (%pi-app-display-jobs app) #f) => #f)

(check-report)
