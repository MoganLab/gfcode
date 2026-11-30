;; pi-session-custom-message-entry
;; 构造 Pi v3 扩展消息条目。
;;
;; 语法
;; ----
;; (pi-session-custom-message-entry id parent-id timestamp custom-type content display [details])
;;
;; 参数
;; ----
;; id、parent-id、timestamp : 会话公共字段。custom-type : 扩展类型字符串。
;; content : 文本或块数组。display : 是否展示。details : 可选 JSON 元数据。
;;
;; 返回值
;; ----
;; 会话条目；省略 details 与显式 null 不同。

(import (liii check) (liii json) (liii pi code core session-entry))
(check-set-mode! 'report-failed)

(define (make-note . details)
  (pi-session-entry->json (apply pi-session-custom-message-entry "m" "s" "ts" "note" "" #f details)
  ) ;pi-session-entry->json
) ;define
(check-false (assoc "details" (make-note)))
(check (json-ref (make-note 'null) "details") => 'null)

(define blocks (string->json "[{\"type\":\"text\",\"text\":\"quote\\\"\"}]"))

(define json
  (pi-session-entry->json (pi-session-custom-message-entry "m" "s" "ts" "note" blocks 'false '(()))
  ) ;pi-session-entry->json
) ;define

(define extended (append json '(("future" . #(false null)))))
(check (pi-session-entry->json (json->pi-session-entry extended)) => extended)
(check (json-ref json "type") => "custom_message")
(check (json-ref json "content") => blocks)

(check-report)
