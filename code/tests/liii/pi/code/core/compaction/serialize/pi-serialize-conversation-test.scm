;; pi-serialize-conversation
;; 将会话消息列表序列化为纯文本。
;;
;; 语法
;; ----
;; (pi-serialize-conversation msgs)
;;
;; 参数
;; ----
;; msgs : list
;; 会话消息列表。
;;
;; 返回值
;; ----
;; string
;; 序列化后的会话文本。

(import (liii check)
  (liii string)
  (liii unicode)
  (liii pi ai message)
  (liii pi code core compaction serialize)
  (liii pi code core compaction)
) ;import

(check-set-mode! 'report-failed)

(let* ((msgs
         (list (pi-user-message "hello")
           (pi-assistant-message
             (list (pi-text-block "world")
               (pi-tool-call-block "id-1" "read" '(("path" . "/tmp/a")) #f)
             ) ;list
           ) ;pi-assistant-message
           (pi-tool-result-message "id-1" "read" "file body" #f)
         ) ;list
       ) ;msgs
       (text (pi-serialize-conversation msgs))
      ) ;
  (check-true (string-contains? text "[User]: hello"))
  (check-true (string-contains? text "[Assistant]: world"))
  (check-true (string-contains? text "[Assistant tool calls]: read(path=\"/tmp/a\")")
  ) ;check-true
  (check-true (string-contains? text "[Tool result]: file body"))
) ;let*

;; thinking 不进入序列化文本
(let ((text
        (pi-serialize-conversation
          (list (pi-assistant-message (list (pi-thinking-block "secret") (pi-text-block "visible"))
                ) ;pi-assistant-message
          ) ;list
        ) ;pi-serialize-conversation
      ) ;text
     ) ;
  (check-false (string-contains? text "secret"))
  (check-true (string-contains? text "visible"))
) ;let

;; 工具结果超过 2000 个 Unicode 码点时，序列化结果必须仍是合法 UTF-8。
;; 复现自动压缩 HTTP 400 的场景：1998 个 ASCII 字符后接中文，字节数超过
;; 2000 但码点数等于上限，截断点不能落在多字节字符中间。
(let* ((body (string-append (make-string 1998 #\a) "中文"))
       (text (pi-serialize-conversation (list (pi-tool-result-message "id-1" "read" body #f))
             ) ;pi-serialize-conversation
       ) ;text
      ) ;
  ;; 码点数等于 2000 上限，工具结果应完整保留、不截断。
  (check-true (string-contains? text (string-append "[Tool result]: " body)))
  (check (utf8-replace-invalid text) => text)
) ;let*

;; 工具结果码点数刚超过上限：截断到 2000 个码点，且边界处的中文字符保持完整。
(let* ((body (string-append (make-string 1998 #\a) "中文尾"))
       (text (pi-serialize-conversation (list (pi-tool-result-message "id-1" "read" body #f))
             ) ;pi-serialize-conversation
       ) ;text
       (prefix (string-append "[Tool result]: " (make-string 1998 #\a) "中文"))
      ) ;
  (check-true (string-contains? text prefix))
  (check-true (string-ends? text "\n\n[... 1 more characters truncated]"))
  (check (utf8-replace-invalid text) => text)
) ;let*

(check-report)
