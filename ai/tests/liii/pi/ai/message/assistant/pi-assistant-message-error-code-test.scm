;; pi-assistant-message-error-code
;; assistant 消息错误码的构造与 JSON 往返。
;;
;; 语法
;; ----
;; (pi-assistant-message content :error-code code)
;;
;; 参数
;; ----
;; code 为协议适配器识别出的结构化错误码。
;;
;; 返回值
;; ----
;; pi-assistant-message-error-code 返回错误码，消息 JSON 往返后保留该值。

(import (liii check) (liii pi ai message))
(check-set-mode! 'report-failed)

(let* ((msg (pi-assistant-message '()
              :stop-reason   "error"
              :error-message "HTTP 400: context too large"
              :error-code    "context_length_exceeded"
            ) ;pi-assistant-message
       ) ;msg
       (json (pi-message->json msg))
       (decoded (json->pi-message json))
      ) ;
  (check (pi-assistant-message-error-code msg) => "context_length_exceeded")
  (check (cdr (assoc "errorCode" json)) => "context_length_exceeded")
  (check (pi-assistant-message-error-code decoded) => "context_length_exceeded")
) ;let*

(check-false (pi-assistant-message-error-code (pi-assistant-message "plain")))

(check-report)
