;; pi-context-overflow?
;; 判断服务端是否明确拒绝了过长的上下文。
;;
;; 语法
;; ----
;; (pi-context-overflow? api status body)
;;
;; 参数
;; ----
;; api 为协议名，status 为 HTTP 状态码，body 为响应正文。
;;
;; 返回值
;; ----
;; 布尔值。无效正文、额度限制和其他参数错误返回 #f。
(import (liii check) (liii pi ai limits))
(check-set-mode! 'report-failed)

(define too-long
  "{\"error\":{\"code\":\"context_length_exceeded\",\"message\":\"too long\"}}"
) ;define
(check-true (pi-context-overflow? "openai-responses" 400 too-long))
(check-true (pi-context-overflow? "openai-completions" 400 too-long))
(check-true (pi-context-overflow? "anthropic-messages"
              400
              "{\"error\":{\"type\":\"invalid_request_error\",\"message\":\"prompt is too long: 10001 tokens > 10000 maximum\"}}"
            ) ;pi-context-overflow?
) ;check-true
(check-true (pi-context-overflow? "google-generative-ai"
              400
              "{\"error\":{\"status\":\"INVALID_ARGUMENT\",\"message\":\"The input token count (9000) exceeds the maximum number of tokens allowed (8192).\"}}"
            ) ;pi-context-overflow?
) ;check-true
(check-false (pi-context-overflow? "openai-responses" 429 too-long))
(check-false (pi-context-overflow? "openai-responses" 400 "context_length_exceeded")
) ;check-false
(check-false (pi-context-overflow? "openai-completions"
               400
               "{\"error\":{\"message\":\"invalid max_tokens\"}}"
             ) ;pi-context-overflow?
) ;check-false

(check-report)
