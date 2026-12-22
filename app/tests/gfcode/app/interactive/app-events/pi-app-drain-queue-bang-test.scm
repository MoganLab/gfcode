;; pi-app-drain-queue!
;; 排空并派发处理任务执行队列中排队的消息。
;;
;; 语法
;; ----
;; (pi-app-drain-queue! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ------
;; boolean
;; 成功派发并渲染消息时返回 #t；队列空、忙碌或派发 jobs 通道失败时返回 #f。
;; 派发失败时消息保留在队列中，队列恢复 idle，并显示错误提示。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii pi agent queue)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

;; 1. 初始空队列返回 #f
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check-false (pi-app-drain-queue! app))
) ;let

;; 2. jobs 通道关闭（不可用）导致发送失败：消息保留、队列恢复 idle、提示错误
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (q (pi-app-queue app))
       (jobs (pi-app-jobs-chan app))
      ) ;
  (chan-close! jobs)
  (pi-queue-enqueue! q "task-1")
  (pi-queue-enqueue! q "task-2")
  (check-false (pi-app-drain-queue! app))
  (check-true (pi-queue-idle? q))
  (check (pi-queue-items q) => '("task-1" "task-2"))
  (check (pi-app-flash-message app) => "Failed to dispatch task to worker")
  (check-false (pi-app-drain-queue! app))
  (check (pi-queue-items q) => '("task-1" "task-2"))
) ;let*

(check-report)
