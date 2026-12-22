;; 历史恢复保留 question 工具结果详情
;; 会话恢复后 question 卡片按 answers/cancelled 摘要展示，
;; 而非把 details 打印成 S-expression 或丢失答案信息。
;;
;; 语法
;; ----
;; (pi-app-rebuild-history! app session-file)
;;
;; 参数
;; ----
;; app : pi-app?
;; session-file : string
;; 目标会话 JSONL 文件路径。
;;
;; 返回值
;; ----
;; boolean

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii shutil)
  (liii string)
  (liii tui)
  (liii pi code core session-manager)
  (gfcode app interactive app)
  (gfcode app interactive app-history)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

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

(define %tmp-dir
  (path->string (path-join (path-temp-dir) "test-pi-app-history-question"))
) ;define

(define (make-session-file name)
  (let ((dir (path->string (path-join %tmp-dir name))))
    (path-mkdir dir :parents #t :exist-ok #t)
    (path->string (path-join dir "session.jsonl"))
  ) ;let
) ;define

(define (write-question-session! file)
  (save-session-header! file "sess-q" "2026-11-04T08:00:00.000Z" %tmp-dir)
  (save-session-message! file
    "{\"role\":\"user\",\"content\":\"请确认范围\"}" "m1" #f
    "2026-11-04T08:00:01.000Z"
  ) ;save-session-message!
  (save-session-message! file
    (string-append "{\"role\":\"assistant\",\"content\":["
      "{\"type\":\"toolCall\",\"id\":\"call-q\",\"name\":\"question\","
      "\"arguments\":{\"questions\":[{\"id\":\"scope\",\"prompt\":\"Scope?\","
      "\"options\":[{\"value\":\"local\",\"label\":\"Local\"}]}]}}" "]}"
    ) ;string-append
    "m2"
    "m1"
    "2026-11-04T08:00:02.000Z"
  ) ;save-session-message!
  (save-session-message! file
    (string-append "{\"role\":\"toolResult\",\"toolCallId\":\"call-q\",\"toolName\":\"question\","
      "\"content\":[{\"type\":\"text\",\"text\":\"scope: Local\"}],\"isError\":false,"
      "\"details\":{\"questions\":[],"
      "\"answers\":[{\"id\":\"scope\",\"value\":\"local\",\"label\":\"Local\","
      "\"wasCustom\":false,\"index\":1}],\"cancelled\":false}}"
    ) ;string-append
    "m3"
    "m2"
    "2026-11-04T08:00:03.000Z"
  ) ;save-session-message!
  file
) ;define

(when (file-exists? %tmp-dir)
  (rmtree %tmp-dir)
) ;when
(path-mkdir %tmp-dir :parents #t :exist-ok #t)

;; 恢复后 question 卡片显示答案摘要，而非 details 的 S-expression
(let* ((file (write-question-session! (make-session-file "a")))
       (vt (make-virtual-terminal :width 100 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda (a msg) #t)))
       (ok? (pi-app-rebuild-history! app file))
       (text (chat-text app))
      ) ;
  (check-true ok?)
  (check-true (string-contains? text "question 1 question"))
  (check-true (string-contains? text "✓ scope: 1. Local"))
  (check-false (string-contains? text "wasCustom"))
  (check-false (string-contains? text "details"))
  (check (length (%pi-app-tool-cards app)) => 1)
) ;let*

(check-report)
