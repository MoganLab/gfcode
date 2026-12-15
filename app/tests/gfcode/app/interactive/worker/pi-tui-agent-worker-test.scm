;; pi-tui-agent-worker
;; 启动交互模式后台 Agent Worker 线程循环处理 jobs-chan 任务。
;;
;; 语法
;; ----
;; (pi-tui-agent-worker jobs-chan event-chan abort-chan)
;;
;; 参数
;; ----
;; jobs-chan : chan?
;; 待执行任务接收通道。
;; event-chan : chan?
;; 事件投递通道。
;; abort-chan : chan?
;; 中断控制通道。
;;
;; 返回值
;; ----
;; any
;; 默认模型文件缺失时发送恢复提示并继续处理目录刷新，任务通道关闭时退出。

(import (scheme base)
  (liii check)
  (liii go)
  (liii os)
  (liii path)
  (liii tempfile)
  (liii string)
  (gfcode app interactive worker)
) ;import

(check-set-mode! 'report-failed)

;; 1. jobs-chan 关闭时 Worker 正常结束循环退出
(let* ((jobs-ch (make-chan 4)) (ev-ch (make-chan 4)) (abort-ch (make-chan 4)))
  (chan-close! jobs-ch)
  (pi-tui-agent-worker jobs-ch ev-ch abort-ch)
  (check-true #t)
) ;let*

;; 空目录也能接收 /login 的刷新任务，启动提示不能终止 worker。
(with-temp-dir
  (lambda (dir)
    (define jobs (make-chan 4))
    (define events (make-chan 4))
    (define saved (getenv "PI_CODING_AGENT_DIR"))
    (path-write-text (path-join dir "settings.json")
      "{\"defaultProvider\":\"gfcode-go-cn\",\"defaultModel\":\"zai-org/glm-5.2-maas\"}"
    ) ;path-write-text
    (chan-send! jobs (list 'reload_models dir))
    (chan-close! jobs)
    (dynamic-wind (lambda () (putenv "PI_CODING_AGENT_DIR" dir))
      (lambda () (pi-tui-agent-worker jobs events (make-chan 4)))
      (lambda ()
        (if saved (putenv "PI_CODING_AGENT_DIR" saved) (unsetenv "PI_CODING_AGENT_DIR"))
      ) ;lambda
    ) ;dynamic-wind
    (let ((notice (chan-try-recv! events #f)))
      (check (car notice) => 'assistant_text)
      (for-each
        (lambda (text) (check-true (string-contains? (cadr notice) text)))
        '("gfcode-go-cn" "zai-org/glm-5.2-maas" "/login" "OAuth"
          "同步模型列表" "/model")
      ) ;for-each
    ) ;let
    (check (chan-try-recv! events #f) => (list 'models_updated dir))
  ) ;lambda
) ;with-temp-dir

(check-report)
