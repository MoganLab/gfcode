;; session_file 事件处理
;; worker 惰性创建/解析当前会话文件后投递 session_file 事件，app-events 记录为
;; pi-app-session-file，使退出统计 (pi-app-exit-summary) 始终基于当前会话而非
;; 回退到 session-dir 内最新文件。
;;
;; 语法
;; ----
;; （本测试文件不导出函数，仅驱动事件处理并断言 pi-app-session-file 更新）
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ------
;; unspecified
;; 无返回值。

(import (scheme base)
  (liii check)
  (liii string)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-events)
  (gfcode app interactive exit-summary)
) ;import

(check-set-mode! 'report-failed)

;; 1. 投递 session_file 事件后 pi-app-session-file 被更新为事件载荷路径
(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (a m) #t)
            ) ;make-pi-app
       ) ;app
       (ch (pi-app-event-chan app))
      ) ;
  ;; 未传 :session-file 构建时初始为 #f
  (check (pi-app-session-file app) => #f)
  (chan-send! ch (list 'session_file "/tmp/current-session.jsonl"))
  (pi-app-poll-events! app)
  (check (pi-app-session-file app) => "/tmp/current-session.jsonl")
) ;let*

;; 2. 多次投递以最后一次为准（/resume 切换会话后路径随之更新）
(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (a m) #t)
            ) ;make-pi-app
       ) ;app
       (ch (pi-app-event-chan app))
      ) ;
  (chan-send! ch (list 'session_file "/tmp/first.jsonl"))
  (pi-app-poll-events! app)
  (chan-send! ch (list 'session_file "/tmp/second.jsonl"))
  (pi-app-poll-events! app)
  (check (pi-app-session-file app) => "/tmp/second.jsonl")
) ;let*

;; 3. 记录的路径驱动退出统计：指向有助手回合的会话文件时返回该会话的摘要，
;;    而非回退到 session-dir 内最新文件
(let* ((app (make-pi-app
              :terminal     (make-virtual-terminal :width 80 :height 24)
              :session-file #f
              :handler      (lambda (a m) #t)
            ) ;make-pi-app
       ) ;app
       (ch (pi-app-event-chan app))
       (fixture "tests/fixtures/pi-agent-markdown.jsonl")
      ) ;
  (chan-send! ch (list 'session_file fixture))
  (pi-app-poll-events! app)
  (let ((summary (pi-app-exit-summary app)))
    (check-true (string? summary))
    (when (string? summary)
      (check-true (string-contains? summary "轮次: 1"))
      (check-true (string-contains? summary "模型: fixture"))
    ) ;when
  ) ;let
) ;let*

;; 4. /compact 成功后由 session_history_rebuild 事件刷新当前聊天历史
(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (a m) #t)
            ) ;make-pi-app
       ) ;app
       (ch (pi-app-event-chan app))
       (fixture "tests/fixtures/pi-agent-markdown.jsonl")
      ) ;
  (check (pi-app-chat app) => '())
  (chan-send! ch (list 'session_history_rebuild fixture))
  (pi-app-poll-events! app)
  (check-true (pair? (pi-app-chat app)))
) ;let*

(check-report)
