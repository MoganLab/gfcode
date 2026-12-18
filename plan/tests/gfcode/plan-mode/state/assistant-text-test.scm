;; assistant-text
;; 从助手消息中提取文本内容。
;;
;; 语法
;; ----
;; (assistant-text msg visible-only?)
;;
;; 参数
;; ----
;; msg : assistant-message 或 json-object
;; 助手消息记录或其 JSON 形态。
;;
;; visible-only? : boolean
;; 为 #t 时只取 text 块；为 #f 时同时取 thinking 块。
;;
;; 返回值
;; ----
;; string
;; 拼接后的文本；非助手消息返回空串。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii string)
  (liii json)
  (liii pi ai message)
  (gfcode plan-mode state)
) ;import
(check-set-mode! 'report-failed)

(define msg
  (pi-assistant-message (list (pi-thinking-block "thinking here") (pi-text-block "visible text"))
  ) ;pi-assistant-message
) ;define
(check (assistant-text msg #t) => "visible text")
(check (string-contains? (assistant-text msg #f) "thinking here") => #t)
(check (assistant-text (string->json "{\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"hi\"}]}"
                       ) ;string->json
         #t
       ) ;assistant-text
  =>
  "hi"
) ;check
(check (assistant-text (string->json "{\"role\":\"user\",\"content\":[]}") #t)
  =>
  ""
) ;check

(check-report)
