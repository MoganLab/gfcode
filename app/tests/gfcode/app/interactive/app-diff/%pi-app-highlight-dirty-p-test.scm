;; %pi-app-highlight-dirty?
;; 查询当前 diff 轮次是否存在可能尚未提交的高亮请求。
;;
;; 语法
;; ----
;; (%pi-app-highlight-dirty? app)
;;
;; 参数
;; ----
;; app：使用虚拟终端的应用实例。
;;
;; 返回值
;; ------
;; 没有活动 diff 轮次或没有待提交请求时返回 #f；存在可能尚未提交的请求时返回 #t。
;; 请求已提交但 worker 尚未返回结果时返回 #f；通道已满未提交时保持 #t。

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

(define jobs (%pi-app-display-jobs app))

(check-false (%pi-app-highlight-dirty? app))

(chan-send! (pi-app-event-chan app) '(run_started 1) 100)
(pi-app-poll-events! app)
(check-false (%pi-app-highlight-dirty? app))

(chan-send! (pi-app-event-chan app)
  '(tool_execution_start "w1" "write" (("path" . "a.scm")))
  100
) ;chan-send!
(chan-send! (pi-app-event-chan app)
  '(diff_result 1 "w1" "a.scm" "+line\n" 1 0 1)
  100
) ;chan-send!
(pi-app-poll-events! app)
(check-false (%pi-app-highlight-dirty? app))

(do ((i 0 (+ i 1)))
  ((= i 16))
  (chan-try-send! jobs i)
) ;do
(chan-send! (pi-app-event-chan app)
  '(tool_execution_end "w1" "write" (("path" . "a.scm")) #f "Saved")
  100
) ;chan-send!
(pi-app-poll-events! app)
(check-true (%pi-app-highlight-dirty? app))

(chan-send! (pi-app-event-chan app)
  '(tool_execution_start "w2" "write" (("path" . "b.scm")))
  100
) ;chan-send!
(chan-send! (pi-app-event-chan app)
  '(tool_execution_end "w2" "write" (("path" . "b.scm")) #f "Saved")
  100
) ;chan-send!
(chan-send! (pi-app-event-chan app)
  '(diff_result 1 "w2" "b.scm" "+line2\n" 1 0 1)
  100
) ;chan-send!
(pi-app-poll-events! app)
(check-true (%pi-app-highlight-dirty? app))

(chan-send! (pi-app-event-chan app) '(agent_settled #f) 100)
(pi-app-poll-events! app)
(check-true (%pi-app-highlight-dirty? app))

(do ((i 0 (+ i 1)))
  ((= i 16))
  (chan-try-recv! jobs #f)
) ;do
(pi-app-poll-events! app)
(check-false (%pi-app-highlight-dirty? app))
(check
  (length
    (let loop
      ((acc '()))
      (let ((j (chan-try-recv! jobs #f)))
        (if j (loop (cons j acc)) acc)
      ) ;let
    ) ;let
  ) ;length
  =>
  2
) ;check

(check-report)
