;; %pi-app-tool-pending-bash-count
;; 运行中 bash 工具计数：随工具开始/完成事件维护，供计时器巡检 O(1) 判断。
;;
;; 语法
;; ----
;; (%pi-app-tool-pending-bash-count app)
;; (%pi-app-tool-pending-bash-inc! app)
;; (%pi-app-tool-pending-bash-dec! app)
;; (%pi-app-tool-pending-bash-sync! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ------
;; exact integer?
;; %pi-app-tool-pending-bash-count 返回计数器当前值（非负整数）；
;; inc!/dec!/sync! 返回未指定值并更新计数，dec! 不会使计数小于 0。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii date-time current-time)
  (liii go)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii tui)
  (liii pi code core session-manager)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive views)
  (gfcode app interactive app-diff)
  (gfcode app interactive app-history)
  (gfcode app interactive app-tool-timer)
  (gfcode app interactive worker-emit)
) ;import

(check-set-mode! 'report-failed)

;; 1. 初始计数为 0，inc/dec 非负截断
(let ((app (make-pi-app :terminal (make-virtual-terminal 80 24))))
  (check (%pi-app-tool-pending-bash-count app) => 0)
  (%pi-app-tool-pending-bash-dec! app)
  (check (%pi-app-tool-pending-bash-count app) => 0)
  (%pi-app-tool-pending-bash-inc! app)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (%pi-app-tool-pending-bash-dec! app)
  (check (%pi-app-tool-pending-bash-count app) => 0)
) ;let

;; 2. bash 开始/完成与多个并行 bash 计数一致，非 bash 工具不计入
(let* ((app (make-pi-app :terminal (make-virtual-terminal 80 24) :handler (lambda _ #t))
       ) ;app
       (emit (make-tui-emit (pi-app-event-chan app)))
      ) ;
  (define (emit-bash . ev)
    (apply emit ev)
    (pi-app-poll-events! app)
  ) ;define
  (emit-bash 'tool_execution_start "b1" "bash" '(("command" . "sleep 1")))
  (emit-bash 'tool_execution_start "r1" "read" '(("path" . "a.scm")))
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (check (pi-app-has-pending-bash-tool? app) => #t)
  (emit-bash 'tool_execution_start "b2" "bash" '(("command" . "sleep 2")))
  (check (%pi-app-tool-pending-bash-count app) => 2)
  ;; 同一 id 重复 start 不重复计数
  (emit-bash 'tool_execution_start "b1" "bash" '(("command" . "sleep 1")))
  (check (%pi-app-tool-pending-bash-count app) => 2)
  ;; 完成 b1（失败），b2 仍在运行
  (emit-bash 'tool_execution_end "b1" "bash" "err" #t 100)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (pi-app-tool-timer-tick! app)
  (check-true (number? (pi-app-tool-timer-last-tick app)))
  ;; 完成 b2 后计时器在下一拍复位 last-tick，计数为 0
  (emit-bash 'tool_execution_end "b2" "bash" "ok" #f 200)
  (check (%pi-app-tool-pending-bash-count app) => 0)
  (check-false (pi-app-has-pending-bash-tool? app))
  (check-false (pi-app-tool-timer-tick! app))
  (check (pi-app-tool-timer-last-tick app) => #f)
  ;; 重复 end 不会把计数减为负数
  (emit-bash 'tool_execution_end "b2" "bash" "err" #t 200)
  (check (%pi-app-tool-pending-bash-count app) => 0)
) ;let*

;; 3. run_started 清空旧索引后重算计数，结束事件即使缺失 start 也能正确递减
(let* ((app (make-pi-app :terminal (make-virtual-terminal 80 24)))
       (ch (pi-app-event-chan app))
      ) ;
  (chan-send! ch '(run_started 1))
  (chan-send! ch '(tool_execution_start "b" "bash" '(("command" . "sleep 5"))))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (chan-send! ch '(run_started 2))
  (pi-app-poll-events! app)
  ;; run_started 清空工具索引，计数同步归零；chat 中的孤儿卡不计入活跃索引
  (check (%pi-app-tool-pending-bash-count app) => 0)
  ;; 结束事件补上，计数保持 0
  (chan-send! ch '(tool_execution_end "b" "bash" "done" #f 10))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 0)
  ;; 未收到 start 直接收到 end：卡片建成即完成，计数不为负
  ;; （前一个 run 遗留的 chat 卡片仍 pending，查询接口保持原 chat 兜底语义）
  (chan-send! ch '(tool_execution_end "orphan" "bash" "done" #f 10))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 0)
) ;let*

;; 3b. A 正在运行时收到缺失 start 的 B 的 end：不扣减 A 的计数，计时器继续刷新
(let* ((app (make-pi-app :terminal (make-virtual-terminal 80 24)))
       (ch (pi-app-event-chan app))
      ) ;
  (chan-send! ch '(tool_execution_start "bA" "bash" '(("command" . "sleep 5"))))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (pi-app-tool-timer-tick! app)
  (check-true (number? (pi-app-tool-timer-last-tick app)))
  (chan-send! ch '(tool_execution_end "bB" "bash" "done" #f 10))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (check-true (pi-app-has-pending-bash-tool? app))
  (pi-app-tool-timer-last-tick-set! app (- (current-monotonic-millis) 1000))
  (check-true (pi-app-tool-timer-tick! app))
  (chan-send! ch '(tool_execution_end "bA" "bash" "done" #f 10))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 0)
) ;let*

;; 4. %pi-app-reset-diff! 与历史重建同步复位计数；非标准 chat 卡片路径保留查询语义
(let* ((app (make-pi-app :terminal (make-virtual-terminal 80 24)))
       (emit (make-tui-emit (pi-app-event-chan app)))
      ) ;
  (emit 'tool_execution_start "b1" "bash" '(("command" . "sleep 5")))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (%pi-app-reset-diff! app)
  (check (%pi-app-tool-pending-bash-count app) => 0)
  ;; 活跃索引已清空，chat 中旧 pending 卡片由查询接口原语义识别，tick 不依赖它
  (check-false (pi-app-tool-timer-tick! app))
  ;; 非标准路径：全新 app 直接加入 chat 容器的 pending bash 卡片
  (let ((app2 (make-pi-app :terminal (make-virtual-terminal 80 24))))
    (let ((card (make-tool-card "bash" '(("command" . "ls")) 'pending)))
      (container-add! (%pi-app-chat app2) card)
      (check (pi-app-has-pending-bash-tool? app2) => #t)
      (tool-card-set-complete! card "ok" #f 10)
      (check (pi-app-has-pending-bash-tool? app2) => #f)
    ) ;let
  ) ;let
  ;; 直接构造 tool-cards 后 sync 可按活跃索引恢复计数
  (let ((card (make-tool-card "bash" '(("command" . "ls")) 'pending)))
    (%pi-app-tool-cards-set! app (list (cons "manual" card)))
    (%pi-app-tool-pending-bash-sync! app)
    (check (%pi-app-tool-pending-bash-count app) => 1)
    (%pi-app-tool-cards-set! app '())
  ) ;let
  ;; 会话切换重建历史后，旧会话未结束 bash 计数归零
  (let* ((tmp (make-temp-dir "gf-pi-bash-timer-history-"))
         (file (path->string (path-join tmp "s.jsonl")))
         (date "2026-12-24T00:00:00.000Z")
        ) ;
    (save-session-header! file "s1" date tmp)
    (save-session-message! file
      "{\"role\":\"user\",\"content\":[{\"type\":\"text\",\"text\":\"hi\"}]}"
      "u1" #f date
    ) ;save-session-message!
    (%pi-app-tool-pending-bash-inc! app)
    (check (pi-app-rebuild-history! app file) => #t)
    (check (%pi-app-tool-pending-bash-count app) => 0)
  ) ;let*
) ;let*

;; 5. 缺失 tool_execution_end 的中断结算：结束未完成 bash，计数与计时器复位
(let* ((app (make-pi-app :terminal (make-virtual-terminal 80 24)))
       (ch (pi-app-event-chan app))
      ) ;
  (chan-send! ch
    '(tool_execution_start "bash-a" "bash" '(("command" . "sleep 5")))
  ) ;chan-send!
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (pi-app-tool-timer-tick! app)
  (check-true (number? (pi-app-tool-timer-last-tick app)))
  (let ((card (cdar (%pi-app-tool-cards app))))
    (tool-card-set-output! card "partial output")
    (chan-send! ch '(agent_settled #t))
    (pi-app-poll-events! app)
    (check (%pi-app-tool-pending-bash-count app) => 0)
    (check-false (pi-app-tool-timer-tick! app))
    (check-false (pi-app-tool-timer-last-tick app))
    (pi-app-tool-timer-last-tick-set! app (- (current-monotonic-millis) 1000))
    (check-false (pi-app-tool-timer-tick! app))
    (check-false (pi-app-tool-timer-last-tick app))
    (pi-app-render! app)
    (let ((screen-text
            (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
          ) ;screen-text
         ) ;
      (check-true (string-contains? screen-text "Aborted"))
      (check-true (string-contains? screen-text "partial output"))
      (check-false (string-contains? screen-text "Elapsed"))
    ) ;let
    ;; 迟到的重复 end 不再扣减计数或恢复计时器
    (chan-send! ch '(tool_execution_end "bash-a" "bash" "late" #f 20))
    (pi-app-poll-events! app)
    (check (%pi-app-tool-pending-bash-count app) => 0)
    (check-false (pi-app-tool-timer-tick! app))
    (check-false (pi-app-tool-timer-last-tick app))
  ) ;let
) ;let*

;; 6. 缺失 tool_execution_end 的异常结算：同样停止刷新
(let* ((app (make-pi-app :terminal (make-virtual-terminal 80 24)))
       (ch (pi-app-event-chan app))
      ) ;
  (chan-send! ch '(run_started 7))
  (chan-send! ch
    '(tool_execution_start "bash-e" "bash" '(("command" . "make test")))
  ) ;chan-send!
  (chan-send! ch '(tool_execution_start "edit-e" "edit" '(("path" . "a.scm"))))
  (chan-send! ch '(tool_execution_end "edit-e" "edit" "edited" #f 20))
  (pi-app-poll-events! app)
  (pi-app-tool-timer-tick! app)
  (check-true (number? (pi-app-tool-timer-last-tick app)))
  (chan-send! ch '(error "provider failed"))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 0)
  (check-false (pi-app-tool-timer-tick! app))
  (check-false (pi-app-tool-timer-last-tick app))
  (pi-app-tool-timer-last-tick-set! app (- (current-monotonic-millis) 1000))
  (check-false (pi-app-tool-timer-tick! app))
  ;; 已完成的非 bash 卡片保留在索引中，迟到的 diff 结果仍可应用
  (check-true (pair? (assoc "edit-e" (%pi-app-tool-cards app))))
  (chan-send! ch '(diff_result 7 "edit-e" "a.scm" "+new" 1 0 0))
  (pi-app-poll-events! app)
  (pi-app-render! app)
  (let ((screen-text
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;screen-text
       ) ;
    (check-true (string-contains? screen-text "+new"))
  ) ;let
) ;let*

;; 7. High 1 回归：run_started 重置后孤儿卡片被多次周期性审计仍不应重新激活
(let* ((app (make-pi-app :terminal (make-virtual-terminal 80 24)))
       (ch (pi-app-event-chan app))
      ) ;
  ;; 上一轮遗留一个运行中的 bash 卡片
  (chan-send! ch
    '(tool_execution_start "bash-old" "bash" '(("command" . "sleep 5")))
  ) ;chan-send!
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  ;; 新一轮 run_started 清空工具索引并同步，旧卡片成为孤儿，计数归零
  (chan-send! ch '(run_started 2))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 0)
  ;; 连续多次周期性审计：孤儿卡片不得重新激活计数
  (%pi-app-tool-pending-bash-audit! app (current-monotonic-millis))
  (check (%pi-app-tool-pending-bash-count app) => 0)
  (%pi-app-tool-pending-bash-audit! app (current-monotonic-millis))
  (check (%pi-app-tool-pending-bash-count app) => 0)
  (%pi-app-tool-pending-bash-audit! app (current-monotonic-millis))
  (check (%pi-app-tool-pending-bash-count app) => 0)
  ;; 计时器不再为退休的 run 触发整帧重绘
  (check-false (pi-app-tool-timer-tick! app))
  (check-false (pi-app-tool-timer-last-tick app))
  ;; 孤儿卡片仍保留在 chat 中，查询接口保持原扫描语义
  (check-true (pi-app-has-pending-bash-tool? app))
  ;; 新一轮加入新的 pending bash：只统计新卡片，孤儿仍不计入
  (chan-send! ch
    '(tool_execution_start "bash-new" "bash" '(("command" . "sleep 1")))
  ) ;chan-send!
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (chan-send! ch '(tool_execution_end "bash-new" "bash" "ok" #f 10))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 0)
) ;let*

;; 8. High 2 回归：已跟踪卡片被移出界面后审计应释放跟踪并修正计数
(let* ((app (make-pi-app :terminal (make-virtual-terminal 80 24))))
  ;; 非事件路径：直接加入聊天容器的 pending bash 卡片
  (let ((card (make-tool-card "bash" '(("command" . "ls")) 'pending)))
    (container-add! (%pi-app-chat app) card)
    ;; 首次审计纳入跟踪，计数为 1，跟踪表持有该卡片
    (%pi-app-tool-pending-bash-audit! app (current-monotonic-millis))
    (check (%pi-app-tool-pending-bash-count app) => 1)
    (check (hash-table-ref (%pi-app-pending-bash-cards app) card) => 'tracked)
    ;; 卡片从聊天容器移除，但未走完成事件
    (container-clear! (%pi-app-chat app))
    (check-false (pi-app-has-pending-bash-tool? app))
    (check (%pi-app-tool-pending-bash-count app) => 1)
    ;; 下一次审计应清理已脱离界面的条目，计数归零
    (%pi-app-tool-pending-bash-audit! app (current-monotonic-millis))
    (check (%pi-app-tool-pending-bash-count app) => 0)
    ;; 跟踪表不再持有已移除的卡片，on-complete 回调已解除
    (check-false (hash-table-ref (%pi-app-pending-bash-cards app) card))
    ;; 连续多次审计不重复扣减，计数保持 0
    (%pi-app-tool-pending-bash-audit! app (current-monotonic-millis))
    (check (%pi-app-tool-pending-bash-count app) => 0)
    ;; 计数归零后计时器不再触发整帧重绘
    (check-false (pi-app-tool-timer-tick! app))
    (check-false (pi-app-tool-timer-last-tick app))
    ;; 迟到的完成事件不会误扣其他计数
    (tool-card-set-complete! card "late" #f 10)
    (check (%pi-app-tool-pending-bash-count app) => 0)
  ) ;let
) ;let*

;; 9. High 2 补充：移除一张卡片不影响其他仍存在的活跃卡片
(let* ((app (make-pi-app :terminal (make-virtual-terminal 80 24))))
  (let ((card-a (make-tool-card "bash" '(("command" . "a")) 'pending))
        (card-b (make-tool-card "bash" '(("command" . "b")) 'pending))
       ) ;
    (container-add! (%pi-app-chat app) card-a)
    (container-add! (%pi-app-chat app) card-b)
    (%pi-app-tool-pending-bash-audit! app (current-monotonic-millis))
    (check (%pi-app-tool-pending-bash-count app) => 2)
    ;; 仅移除 card-a，保留 card-b
    (container-clear! (%pi-app-chat app))
    (container-add! (%pi-app-chat app) card-b)
    (%pi-app-tool-pending-bash-audit! app (current-monotonic-millis))
    (check (%pi-app-tool-pending-bash-count app) => 1)
    (check (hash-table-ref (%pi-app-pending-bash-cards app) card-b) => 'tracked)
    (check-false (hash-table-ref (%pi-app-pending-bash-cards app) card-a))
    ;; 完成剩余卡片后计数归零
    (tool-card-set-complete! card-b "ok" #f 10)
    (check (%pi-app-tool-pending-bash-count app) => 0)
  ) ;let
) ;let*

(check-report)
