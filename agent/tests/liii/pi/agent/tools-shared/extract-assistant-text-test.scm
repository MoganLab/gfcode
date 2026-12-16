;; extract-assistant-text
;; 从 Assistant 响应消息中提取并合并所有的文本内容块。
;;
;; 语法
;; ----
;; (extract-assistant-text msg)
;;
;; 参数
;; ----
;; msg : any?，Assistant / user / toolResult 消息 record 或含 content
;;     字段的消息 alist；content 可为块列表或字符串列表（字符串
;;     元素转文本块，不丢失文本）。
;;
;; 返回值
;; ----
;; string?，由换行符连接的所有文本块内容；若无文本块则返回 ""。

(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi agent tools-shared)
) ;import

(check-set-mode! 'report-failed)

;; 1. 提取单个文本块
(let ((msg
        '((role . "assistant")
          (content ((type . "text") (text . "Hello world"))))
      ) ;msg
     ) ;
  (check (extract-assistant-text msg) => "Hello world")
) ;let

;; 2. 提取多个文本块并自动用换行连接，忽略非文本块（如 toolCall）
(let ((msg
        '((role . "assistant")
          (content ((type . "text") (text . "Line 1"))
            ((type . "toolCall") (name . "bash"))
            ((type . "text") (text . "Line 2"))))
      ) ;msg
     ) ;
  (check (extract-assistant-text msg) => "Line 1\nLine 2")
) ;let

;; 3. 无 content 或 content 为空列表
(check (extract-assistant-text '((role . "assistant"))) => "")
(check (extract-assistant-text '((content))) => "")

;; 4. 字符串列表 content 的 user 消息：逐元素转文本块，文本不丢失
(check (extract-assistant-text (pi-user-message '("hello" "world")))
  =>
  "hello\nworld"
) ;check

;; 5. 字符串列表 content 的 toolResult 消息同样提取全部文本
(check (extract-assistant-text (pi-make-tool-result-msg "call_1" "bash" '("a"
                                                                          "b") #f))
  =>
  "a\nb"
) ;check

;; 6. alist 消息的字符串列表 content
(check (extract-assistant-text '((role . "assistant") (content "x" "y")))
  =>
  "x\ny"
) ;check

(check-report)
