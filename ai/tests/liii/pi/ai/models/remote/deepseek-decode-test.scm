;; %deepseek-decode
;; 解析 DeepSeek 模型标识、思考级别和可选能力。
;;
;; 语法
;; ----
;; (%deepseek-decode text)
;; 参数
;; ----
;; text 为模型列表的 JSON 响应字符串。
;; 返回值
;; ----
;; 返回完整模型向量，字段缺失或分页未完成时抛错。
(import (scheme base)
  (liii check)
  (liii json)
  (liii pi ai models remote deepseek)
) ;import
(check-set-mode! 'report-failed)

(define (invalid? text)
  (catch #t (lambda () (%deepseek-decode text) #f) (lambda args #t))
) ;define
(let ((m (vector-ref (%deepseek-decode "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"id\",\"owned_by\":\"owner\",\"context_window\":123,\"max_output_tokens\":23,\"input_modalities\":[\"text\"],\"effort\":{\"supported_levels\":[\"high\",\"unknown\"]}}]}"
                     ) ;%deepseek-decode
           0
         ) ;vector-ref
      ) ;m
     ) ;
  (check (json-ref m "id") => "id")
  (check (json-ref m "maxTokens") => 23)
  (check (json-ref m "thinkingLevelMap" "high") => "high")
  (check (json-ref m "contextWindow") => 123)
) ;let
(check-true (invalid? "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"id\",\"context_window\":123,\"max_output_tokens\":23,\"input_modalities\":[\"text\"],\"effort\":{\"supported_levels\":[\"high\",\"unknown\"]}}]}"
            ) ;invalid?
) ;check-true
(check-true (invalid? "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"id\",\"owned_by\":\"owner\",\"context_window\":123,\"max_output_tokens\":23,\"input_modalities\":[\"text\"],\"effort\":{\"supported_levels\":[\"high\",\"unknown\"]}}],\"has_more\":true}"
            ) ;invalid?
) ;check-true

(check-report)
