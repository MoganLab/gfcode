;; pi-tui-agent-worker job 级异常边界
;; 单条 job 处理抛错时（cfg 派生、会话文件创建、扩展运行时绑定都在
;; pi-tui-run-worker 的 catch 之外执行），worker 不得退出：必须回投
;; error + agent_settled 让 TUI 解除运行态，并沿用上一份 cfg 继续
;; 接收后续 job。本测试派发两条畸形 job，验证循环在异常后仍然存活。
;;
;; 语法
;; ----
;; (pi-tui-agent-worker jobs-chan event-chan abort-chan)
;;
;; 参数
;; ----
;; jobs-chan : chan?
;; 待执行任务接收通道；关闭且读空时 worker 退出循环。
;; event-chan : chan?
;; 事件投递通道。
;; abort-chan : chan?
;; 中断控制通道。
;;
;; 返回值
;; ----
;; any
;; worker 处理完全部 job 后正常返回；畸形 job 触发 error 与
;; agent_settled 事件各一条，通道关闭后循环退出而不抛错。

(import (scheme base)
  (liii check)
  (liii go)
  (liii pi ai abort)
  (gfcode app interactive worker)
) ;import

(check-set-mode! 'report-failed)

;; 畸形 job（空列表）落到 else 分支：%worker-job-cfg 取 (cadr job) 抛错。
;; 移除 worker 循环的 catch 后，本测试会因未捕获异常直接中止。
(let* ((jobs-ch (make-chan 4)) (ev-ch (make-chan 16)) (abort-ch (make-chan 4)))
  (chan-send! jobs-ch '())
  (chan-send! jobs-ch '())
  (chan-close! jobs-ch)
  (pi-tui-agent-worker jobs-ch ev-ch abort-ch)
  ;; 两条 job 各自结算一次错误，证明异常后循环继续接收后续 job
  (let ((ev1 (chan-recv! ev-ch 1000 #f))
        (ev2 (chan-recv! ev-ch 1000 #f))
        (ev3 (chan-recv! ev-ch 1000 #f))
        (ev4 (chan-recv! ev-ch 1000 #f))
       ) ;
    (check-true (and (pair? ev1) (eq? (car ev1) 'error)))
    (check-true (and (pair? ev2) (eq? (car ev2) 'agent_settled)))
    (check-true (and (pair? ev3) (eq? (car ev3) 'error)))
    (check-true (and (pair? ev4) (eq? (car ev4) 'agent_settled)))
  ) ;let
  (pi-abort-reset!)
) ;let*

(check-report)
