;; pi-tool-result-message-details
;; 保留 Pi 会话中的工具私有 JSON 元数据。
;;
;; 语法
;; ----
;; (pi-tool-result-message-details msg)
;;
;; 参数
;; ----
;; msg：toolResult 消息。
;;
;; 返回值
;; ----
;; 原始 JSON 值；旧消息没有 details 时返回 #f。
(import (liii check) (liii json) (liii pi ai message))
(check-set-mode! 'report-failed)

(define old (pi-tool-result-message "call" "questionnaire" #()))

(define details
  (string->json "{\"answers\":[{\"wasCustom\":false}],\"cancelled\":true}")
) ;define

(define msg
  (pi-tool-result-message "call" "questionnaire" #() :details details)
) ;define
(check (assoc "details" (pi-message->json old)) => #f)
(check (pi-tool-result-message-details old) => #f)
(check
  (pi-tool-result-message-details
    (json->pi-message (string->json (json->string (pi-message->json msg))))
  ) ;pi-tool-result-message-details
  =>
  details
) ;check

;; web_search 等扩展以 symbol 键的 alist、list 和 Scheme 布尔值返回详情。
(let* ((raw
         '((sources ((url . "example"))) (grounded . #t) (input . #f) (empty))
       ) ;raw
       (msg (pi-tool-result-message "w" "web_search" #() :details raw))
       (wire (string->json (json->string (pi-message->json msg))))
      ) ;
  (check (json-ref wire "details")
    =>
    (string->json "{\"sources\":[{\"url\":\"example\"}],\"grounded\":true,\"input\":false,\"empty\":[]}"
    ) ;string->json
  ) ;check
) ;let*

(check-report)
