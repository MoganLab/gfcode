;; pi-app-print-transcript!
;; 交互模式退出后打印完整历史记录到终端。
;;
;; 语法
;; ----
;; (pi-app-print-transcript ...)
;;
;; 参数
;; ----
;; 详见语法说明。
;;
;; 返回值
;; ----
;; any
;; 视具体调用结果而定。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive run)
) ;import

(check-set-mode! 'report)

;; 退出 TUI 后把对话记录打印回主屏（fullscreenExitOutput=transcript）。
;; 回归点：曾对消息列表调用 component-render，触发 type-error 并被静默 catch，
;; 结果退出全屏界面后终端里看不到任何会话内容。

;; 1. 标准终端：对话记录被写到输出端口，且包裹在 synchronized output 中批量输出
(let* ((buf (open-output-string))
       (term (make-standard-terminal :output-port buf))
       (app (make-pi-app :terminal term :handler (lambda (a msg) #t)))
      ) ;
  (pi-app-add-user-message! app "hello transcript")
  (pi-app-add-assistant-text! app "hi there")
  (pi-app-print-transcript! app)
  (let ((out (get-output-string buf)))
    (check-true (string-contains? out "hello transcript"))
    (check-true (string-contains? out "hi there"))
    ;; 对齐上游 TuiAltScreen.stop 行为：同步输出与 autowrap 控制保护
    (check-true (string-contains? out "\x1b;[?2026h"))
    (check-true (string-contains? out "\x1b;[?2026l"))
    (check-true (string-contains? out "\x1b;[?7l"))
    (check-true (string-contains? out "\x1b;[?7h"))
    (check-true (string-contains? out "\r\x1b;[2K"))
  ) ;let
) ;let*

;; 2. 没有消息时不输出任何内容
(let* ((buf (open-output-string))
       (term (make-standard-terminal :output-port buf))
       (app (make-pi-app :terminal term :handler (lambda (a msg) #t)))
      ) ;
  (pi-app-print-transcript! app)
  (check (get-output-string buf) => "")
) ;let*

;; 恢复时仍展示旧消息；共享退出清理只把恢复后追加的消息写到主屏。
(let* ((buf (open-output-string))
       (term (make-standard-terminal :output-port buf))
       (file "tests/fixtures/pi-agent-markdown.jsonl")
       (app (make-pi-app :terminal term :session-file file :handler (lambda (a msg) #t))
       ) ;app
      ) ;
  (check-true (string-contains? (string-join (pi-app-transcript-lines app) "\n") "Markdown?")
  ) ;check-true
  (pi-app-add-user-message! app "new turn 1354")
  (let ((start (string-length (get-output-string buf))))
    (pi-app-print-transcript! app)
    (let ((out (substring (get-output-string buf) start)))
      (check-false (string-contains? out "Markdown?"))
      (check-true (string-contains? out "new turn 1354"))
    ) ;let
  ) ;let
) ;let*

(check-report)
