;; pi-app-exit-summary
;; 退出时计算的最后一个 session 统计摘要文本（时长 / 轮次 / 消息 / token /
;; 缓存 / 模型）。仅当存在会话文件且有助手回合时返回字符串，否则返回 #f。
;;
;; 语法
;; ----
;; (pi-app-exit-summary app) -> string | #f
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; string 或 #f
;; 一行式统计摘要；无会话文件或无助手回合时为 #f。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii string)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive exit-summary)
) ;import

(check-set-mode! 'report-failed)

;; 1. 显式 session-file 指向有助手回合的会话：返回包含全部六个字段的摘要
(let ((app (make-pi-app
             :terminal     (make-virtual-terminal :width 80 :height 24)
             :session-file "tests/fixtures/pi-agent-markdown.jsonl"
             :handler      (lambda (a msg) #t)
           ) ;make-pi-app
      ) ;app
     ) ;
  (let ((summary (pi-app-exit-summary app)))
    (check-true (string? summary))
    (when (string? summary)
      (check-true (string-contains? summary "时长:"))
      (check-true (string-contains? summary "轮次: 1"))
      (check-true (string-contains? summary "消息: 1"))
      (check-true (string-contains? summary "token:"))
      (check-true (string-contains? summary "缓存:"))
      ;; 会话内 assistant 消息记录的模型为 fixture
      (check-true (string-contains? summary "模型: fixture"))
    ) ;when
  ) ;let
) ;let

;; 2. 无会话文件（内存会话，session-dir 为 #f）：返回 #f
(let ((app (make-pi-app
             :terminal    (make-virtual-terminal :width 80 :height 24)
             :no-session? #t
             :handler     (lambda (a msg) #t)
           ) ;make-pi-app
      ) ;app
     ) ;
  (check (pi-app-exit-summary app) => #f)
) ;let

;; 3. 会话文件不存在：返回 #f（不抛错）
(let ((app (make-pi-app
             :terminal     (make-virtual-terminal :width 80 :height 24)
             :session-file "tests/fixtures/does-not-exist.jsonl"
             :handler      (lambda (a msg) #t)
           ) ;make-pi-app
      ) ;app
     ) ;
  (check (pi-app-exit-summary app) => #f)
) ;let

;; 4. 启动后未发消息即退出：session-file 为 #f 时不再回退到 session-dir 内最新
;;    会话文件，即使该目录存在含助手回合的历史会话，也返回 #f，避免误打印上一次
;;    会话的摘要（worker 仅在首次处理消息时才回投 session_file）
(let ((app (make-pi-app
             :terminal     (make-virtual-terminal :width 80 :height 24)
             :session-dir  "tests/fixtures"
             :session-file #f
             :handler      (lambda (a msg) #t)
           ) ;make-pi-app
      ) ;app
     ) ;
  (check (pi-app-session-file app) => #f)
  (check (pi-app-exit-summary app) => #f)
) ;let

(check-report)
