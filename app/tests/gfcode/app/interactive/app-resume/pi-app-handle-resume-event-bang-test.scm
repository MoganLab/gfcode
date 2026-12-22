;; pi-app-handle-resume-event!
;; 处理后台返回的会话恢复成功或失败事件并更新界面。
;;
;; 语法
;; ----
;; (pi-app-handle-resume-event! app ev)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;; ev : list
;; 会话恢复事件（如 '(session_resume_error "reason")）。
;;
;; 返回值
;; ------
;; any
;; 执行界面提示更新与卡片追加的副作用。
;;
;; 当目标会话存在但 pi-app-rebuild-history! 重建返回 #f 时，视为恢复失败：
;; 不更新 session-file/session-name/footer，不清除 todo 快照，不显示
;; "Resumed session" 成功卡片，保留原聊天卡片，仅追加错误卡片，并向
;; jobs-chan 投递 (session_resume_restore prev-file) 让 worker 恢复原会话文件。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii shutil)
  (liii string)
  (liii go)
  (liii tui)
  (liii pi code core session-manager)
  (liii pi code core session-stats)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive footer)
) ;import

(check-set-mode! 'report-failed)

;; 聊天区卡片的纯文本

(define (chat-text app)
  (string-join
    (map
      (lambda (child)
        (string-join (map strip-ansi (component-render child 100)) "\n")
      ) ;lambda
      (pi-app-chat app)
    ) ;map
    "\n"
  ) ;string-join
) ;define

;; 1. 处理恢复失败事件并追加错误卡片
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-handle-resume-event! app '(session_resume_error "file not found"))
  (check-true (pair? (pi-app-chat app)))
) ;let*

;; 2. 处理恢复成功事件：恢复 token 统计并更新 footer
(let* ((file (path->string (path-join (path-temp-dir) "pi-resume-stats-test.jsonl")))
       (vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (when (file-exists? file)
    (delete-file file)
  ) ;when
  (save-session-header! file "res-id" "2026-11-04T08:00:00.000Z" "/tmp")
  (save-session-message! file
    "{\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"hi\"}],\"usage\":{\"input\":100,\"output\":20,\"cacheRead\":900,\"cacheWrite\":0}}"
    "msg-1" #f "2026-11-04T08:00:01.000Z"
  ) ;save-session-message!
  (pi-app-handle-resume-event! app (list 'session_resumed file "ResumedDemo" #f))
  (check (pi-app-session-file app) => file)
  (check (pi-session-token-stats-cache-read (pi-app-tokens app)) => 900)
  (check (pi-session-token-stats-input (pi-app-tokens app)) => 100)
  ;; 恢复的会话按最后一条 assistant usage 换算上下文占比（1020/1000000）
  (check (pi-footer-stats (%pi-app-footer app))
    =>
    "↑100 ↓20 R900 0.1%/1.0M (auto)"
  ) ;check
  (delete-file file)
) ;let*

;; 3. 恢复成功：以目标会话的历史替换当前聊天区，并保留一张状态提示卡片
(let* ((tmp-dir (path->string (path-join (path-temp-dir) "test-pi-resume-event-1323")))
       (file (path->string (path-join tmp-dir "session.jsonl")))
       (vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm :handler (lambda (a msg) #t)))
      ) ;
  (when (file-exists? tmp-dir)
    (rmtree tmp-dir)
  ) ;when
  (path-mkdir tmp-dir :parents #t :exist-ok #t)
  (save-session-header! file "res-1323" "2026-11-04T08:00:00.000Z" tmp-dir)
  (save-session-message! file
    "{\"role\":\"user\",\"content\":\"目标会话的历史提问\"}" "m1" #f
    "2026-11-04T08:00:01.000Z"
  ) ;save-session-message!
  (save-session-message! file
    "{\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"目标会话的历史回答\"}]}"
    "m2" "m1" "2026-11-04T08:00:02.000Z"
  ) ;save-session-message!
  ;; 旧会话的内容先在界面上
  (pi-app-add-user-message! app "旧会话的消息")
  (pi-app-handle-resume-event! app (list 'session_resumed file "ResumedDemo" #f))
  (let ((text (chat-text app)))
    ;; 旧内容被替换，不残留
    (check-false (string-contains? text "旧会话的消息"))
    ;; 目标会话的历史按顺序出现
    (check-true (string-contains? text "目标会话的历史提问"))
    (check-true (string-contains? text "目标会话的历史回答"))
    ;; 末尾保留一次 Resumed session 状态提示
    (check-true (string-contains? text "Resumed session"))
  ) ;let
  (rmtree tmp-dir)
) ;let*

;; 3b. Todo 快照会话隔离：恢复失败保留，恢复成功清除
(let* ((file (path->string (path-join (path-temp-dir) "pi-todos-resume.jsonl")))
       (app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (snap '(((id . 1) (title . "旧会话任务") (status . pending))))
      ) ;
  (when (file-exists? file)
    (delete-file file)
  ) ;when
  (%pi-app-todos-snapshot-set! app snap)
  (pi-app-handle-resume-event! app '(session_resume_error "boom"))
  (check (%pi-app-todos-snapshot app) => snap)
  (%pi-app-todos-snapshot-set! app snap)
  (pi-app-handle-resume-event! app (list 'session_resumed file "New" #f))
  (check (%pi-app-todos-snapshot app) => #f)
  (save-session-header! file "t-res" "2026-11-04T08:00:00.000Z" "/tmp")
  (%pi-app-todos-snapshot-set! app snap)
  (pi-app-handle-resume-event! app (list 'session_resumed file "New" #f))
  (check (%pi-app-todos-snapshot app) => #f)
  (when (file-exists? file)
    (delete-file file)
  ) ;when
) ;let*

;; 4. 恢复失败（目标文件不存在）：不清空当前历史，只追加错误卡片
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm :handler (lambda (a msg) #t)))
      ) ;
  (pi-app-add-user-message! app "原有会话的消息")
  (let ((before (length (pi-app-chat app))))
    (pi-app-handle-resume-event! app
      (list 'session_resumed
        (path->string (path-join (path-temp-dir) "missing-1323.jsonl"))
        #f
      ) ;list
    ) ;pi-app-handle-resume-event!
    (check (length (pi-app-chat app)) => (+ before 1))
    (check-true (string-contains? (chat-text app) "原有会话的消息"))
  ) ;let
) ;let*

;; 5. 目标文件存在但历史重建失败（目标路径为目录）：视为恢复失败，
;;    worker 切回原会话文件，UI 状态与原聊天卡片保持不变
(let* ((tmp-dir (path->string (path-join (path-temp-dir) "test-pi-resume-rebuild-fail"))
       ) ;tmp-dir
       (file-a (path->string (path-join tmp-dir "a.jsonl")))
       (app (make-pi-app
              :terminal     (make-virtual-terminal :width 80 :height 24)
              :session-file file-a
              :handler      (lambda (a msg) #t)
            ) ;make-pi-app
       ) ;app
       (snap '(((id . 1) (title . "旧会话任务") (status . pending))))
      ) ;
  (when (file-exists? tmp-dir)
    (rmtree tmp-dir)
  ) ;when
  (path-mkdir tmp-dir :parents #t :exist-ok #t)
  (save-session-header! file-a "res-a" "2026-11-04T08:00:00.000Z" tmp-dir)
  (pi-app-add-user-message! app "原会话历史")
  (pi-footer-set-session-name! (%pi-app-footer app) "旧会话名")
  (%pi-app-session-name-set! app "旧会话名")
  (%pi-app-todos-snapshot-set! app snap)
  (let ((before-count (length (pi-app-chat app))))
    (pi-app-handle-resume-event! app
      (list 'session_resumed tmp-dir "新会话" #f file-a)
    ) ;pi-app-handle-resume-event!
    (check (length (pi-app-chat app)) => (+ before-count 1))
    (check (pi-app-session-file app) => file-a)
    (check (pi-app-session-name app) => "旧会话名")
    (check (%pi-app-todos-snapshot app) => snap)
    (check-true (string-contains? (chat-text app) "原会话历史"))
    (check-true (string-contains? (chat-text app) "Failed to rebuild session history")
    ) ;check-true
    (check-false (string-contains? (chat-text app) "Resumed session"))
    (check (chan-try-recv! (pi-app-jobs-chan app) #f)
      =>
      (list 'session_resume_restore file-a)
    ) ;check
  ) ;let
  (rmtree tmp-dir)
) ;let*

(check-report)
