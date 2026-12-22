;; pi-app-run-bash!
;; 交互式应用中调度执行单条 Bash 命令。
;;
;; 语法
;; ----
;; (pi-app-run-bash! app command . opts)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;; command : string
;; 待执行的 shell 命令字符串。
;; opts : any
;; 可选关键字参数（如 :excluded?）。
;;
;; 返回值
;; ------
;; boolean
;; 分发成功返回 #t；任务通道满或已关闭导致发送失败时返回 #f，
;; 卡片结算为 error 且不再处于 running 状态。

(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-bash)
  (gfcode app interactive bash)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

;; 1. 执行 bash 命令分发，聊天列表新增卡片
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (res (pi-app-run-bash! app "echo hello"))
      ) ;
  (check-true res)
  (check-true (pair? (pi-app-chat app)))
) ;let*

;; 2. bash 任务通道已满：发送返回 #f，卡片结算为 error，不残留 running 状态
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (ch (make-chan 1))
       (app (make-pi-app :terminal vterm :bash-jobs-chan ch))
      ) ;
  (chan-send! ch 'blocker)
  (check (pi-app-run-bash! app "echo full") => #f)
  (check-true (not (pi-app-bash-running? app)))
  (check-true
    (not (bash-card-running? (cdar (%pi-app-bash-cards app))))
  ) ;check-true
  (let ((rendered
          (string-join
            (map strip-ansi (component-render (cdar (%pi-app-bash-cards app)) 100))
            "\n"
          ) ;string-join
        ) ;rendered
       ) ;
    (check-true (string-contains? rendered "Failed to start bash command"))
  ) ;let
) ;let*

;; 3. bash 任务通道已关闭：捕获 value-error，卡片结算为 error 且不残留 running
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (ch (make-chan 1))
       (app (make-pi-app :terminal vterm :bash-jobs-chan ch))
      ) ;
  (chan-close! ch)
  (check (pi-app-run-bash! app "echo closed") => #f)
  (check-true (not (pi-app-bash-running? app)))
  (check-true
    (not (bash-card-running? (cdar (%pi-app-bash-cards app))))
  ) ;check-true
  (let ((rendered
          (string-join
            (map strip-ansi (component-render (cdar (%pi-app-bash-cards app)) 100))
            "\n"
          ) ;string-join
        ) ;rendered
       ) ;
    (check-true (string-contains? rendered "Failed to start bash command"))
  ) ;let
) ;let*

(check-report)
