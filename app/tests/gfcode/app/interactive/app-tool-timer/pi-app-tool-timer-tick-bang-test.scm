;; pi-app-tool-timer-tick!
;; 运行中 bash 工具卡片 Elapsed 计时器节拍推进与自动重绘触发。
;;
;; 语法
;; ----
;; (pi-app-tool-timer-tick! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ------
;; boolean?
;; 当且仅当有运行中的 bash 工具且自上次刷新满 1000ms 触发了界面重绘时返回 #t，否则返回 #f。

(import (scheme base)
  (liii check)
  (liii string)
  (liii date-time current-time)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive views)
  (gfcode app interactive views tool-card)
  (gfcode app interactive app-tool-timer)
  (gfcode app interactive worker-emit)
) ;import

(check-set-mode! 'report-failed)

;; 1. 无运行中 bash 工具时：tick 返回 #f，无重绘副作用，last-tick 保持为 #f
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 100 :height 30))))
  (check-false (pi-app-tool-timer-tick! app))
  (check-false (pi-app-tool-timer-last-tick app))
) ;let

;; 2. bash 工具运行期间：自动推进 Elapsed 计时
(let* ((vt (make-virtual-terminal :width 100 :height 30))
       (app (make-pi-app :terminal vt))
       (emit (make-tui-emit (pi-app-event-chan app)))
      ) ;
  ;; 启动 bash 工具调用
  (emit 'tool_execution_start "t-1" "bash" '(("command" . "make test")))
  (pi-app-poll-events! app)

  ;; 屏幕上初始显示 Elapsed 0.0s
  (let ((screen-text
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;screen-text
       ) ;
    (check-true (string-contains? screen-text "Elapsed 0.0s"))
  ) ;let

  ;; 首次 tick：记录当前时间戳，返回 #f（避免刚 start 又立刻重复渲染）
  (check-false (pi-app-tool-timer-tick! app))
  (check-true (number? (pi-app-tool-timer-last-tick app)))

  ;; 节拍未满 1000ms：不重绘，返回 #f
  (check-false (pi-app-tool-timer-tick! app))

  ;; 模拟经过 1000ms：tick 返回 #t 并触发重绘，卡片显示 Elapsed 1.0s
  (let* ((card (cdar (%pi-app-tool-cards app))) (now (current-monotonic-millis)))
    (tool-card-set-started-at! card (- (%tool-now-ms) 1050))
    (pi-app-tool-timer-last-tick-set! app (- now 1000))
    (check-true (pi-app-tool-timer-tick! app))
    (let ((screen-text
            (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
          ) ;screen-text
         ) ;
      (check-true (string-contains? screen-text "Elapsed 1.0s"))
      (check-false (string-contains? screen-text "Elapsed 0.0s"))
    ) ;let

    ;; 再次模拟经过 2000ms（总计 3s）：卡片显示 Elapsed 3.0s
    (tool-card-set-started-at! card (- (%tool-now-ms) 3050))
    (pi-app-tool-timer-last-tick-set! app (- (current-monotonic-millis) 1000))
    (check-true (pi-app-tool-timer-tick! app))
    (let ((screen-text
            (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
          ) ;screen-text
         ) ;
      (check-true (string-contains? screen-text "Elapsed 3.0s"))
    ) ;let
  ) ;let*

  ;; 工具执行结束：结算为 Took，且后续 tick 复位为 #f 不再重绘
  (emit 'tool_execution_end "t-1" "bash" "Tests passed" #f 3200)
  (pi-app-poll-events! app)
  (let ((screen-text
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;screen-text
       ) ;
    (check-true (string-contains? screen-text "Took 3.2s"))
    (check-false (string-contains? screen-text "Elapsed"))
  ) ;let
  (check-false (pi-app-tool-timer-tick! app))
  (check-false (pi-app-tool-timer-last-tick app))
) ;let*

;; 3. 非标准路径：pi-app-add-tool-result! 直接加入 pending Bash，tick 仍能自动刷新
(let* ((vt (make-virtual-terminal :width 100 :height 30))
       (app (make-pi-app :terminal vt))
      ) ;
  (pi-app-add-tool-result! app "bash" '(("command" . "make test")) 'pending)
  (check-true (pi-app-has-pending-bash-tool? app))
  ;; 首次 tick 发现非事件路径的卡片，记录 last-tick 并按 1000ms 节拍重绘
  (check-false (pi-app-tool-timer-tick! app))
  (check-true (number? (pi-app-tool-timer-last-tick app)))
  (let ((card (car (pi-app-chat app))))
    (tool-card-set-started-at! card (- (%tool-now-ms) 2050))
    (pi-app-tool-timer-last-tick-set! app (- (current-monotonic-millis) 1000))
    (check-true (pi-app-tool-timer-tick! app))
    (let ((screen-text
            (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
          ) ;screen-text
         ) ;
      (check-true (string-contains? screen-text "Elapsed 2.0s"))
    ) ;let
    ;; 非事件路径直接完成卡片：回调即时注销计数，后续 tick 复位 last-tick
    (tool-card-set-complete! card "ok" #f 1200)
    (check-false (pi-app-tool-timer-tick! app))
    (check-false (pi-app-tool-timer-last-tick app))
    (pi-app-render! app)
    (let ((screen-text
            (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
          ) ;screen-text
         ) ;
      (check-true (string-contains? screen-text "Took 1.2s"))
      (check-false (string-contains? screen-text "Elapsed"))
    ) ;let
  ) ;let
) ;let*

;; 4. 非标准路径：直接 container-add! 加入 chat，计数与 last-tick 随 tick 同步
(let* ((app (make-pi-app :terminal (make-virtual-terminal 100 30)))
       (card (make-tool-card "bash" '(("command" . "ls")) 'pending))
      ) ;
  (container-add! (%pi-app-chat app) card)
  (check-true (pi-app-has-pending-bash-tool? app))
  (check-false (pi-app-tool-timer-tick! app))
  (check-true (number? (pi-app-tool-timer-last-tick app)))
  (tool-card-set-complete! card "ok" #f 500)
  (check-false (pi-app-tool-timer-tick! app))
  (check-false (pi-app-tool-timer-last-tick app))
) ;let*

;; 5. 非事件路径中直接完成已计数的卡片不会留下过期计数
(let* ((app (make-pi-app :terminal (make-virtual-terminal 100 30)))
       (emit (make-tui-emit (pi-app-event-chan app)))
      ) ;
  (emit 'tool_execution_start "t-2" "bash" '(("command" . "sleep 5")))
  (pi-app-poll-events! app)
  (check (%pi-app-tool-pending-bash-count app) => 1)
  (let ((card (cdar (%pi-app-tool-cards app))))
    (tool-card-set-complete! card "ok" #f 100)
    (check (%pi-app-tool-pending-bash-count app) => 0)
    (check-false (pi-app-tool-timer-tick! app))
    (check-false (pi-app-tool-timer-last-tick app))
  ) ;let
) ;let*

(check-report)
