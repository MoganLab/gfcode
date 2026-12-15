;; %kimi-decode
;; 将 Kimi 的思考级别、输入类型及上下文长度映射为模型字段。
;;
;; 语法
;; ----
;; (%kimi-decode text)
;; 参数
;; ----
;; text 为模型列表的 JSON 响应字符串。
;; 返回值
;; ----
;; 返回完整模型向量，字段缺失或分页未完成时抛错。
(import (scheme base)
  (liii check)
  (liii json)
  (liii pi ai models remote kimi-coding)
) ;import
(check-set-mode! 'report-failed)

(define (invalid? text)
  (catch #t (lambda () (%kimi-decode text) #f) (lambda args #t))
) ;define
(let ((m (vector-ref (%kimi-decode "{\"object\":\"list\",\"data\":[{\"id\":\"id\",\"limit\":{\"context\":42},\"reasoning\":{\"type\":\"both\",\"effort\":{\"valid\":[\"high\"]}},\"modalities\":{\"input\":[\"text\",\"audio\",\"image\"]}}]}"
                     ) ;%kimi-decode
           0
         ) ;vector-ref
      ) ;m
     ) ;
  (check (json-ref m "id") => "id")
  (check (json-ref m "input") => #("text" "image"))
  (check (json-ref m "thinkingLevelMap" "high") => "high")
) ;let
(check-true (invalid? "{\"object\":\"list\",\"data\":[{\"id\":\"id\",\"reasoning\":{\"type\":\"both\",\"effort\":{\"valid\":[\"high\"]}},\"modalities\":{\"input\":[\"text\",\"audio\",\"image\"]}}]}"
            ) ;invalid?
) ;check-true
(check-true (invalid? "{\"object\":\"list\",\"data\":[{\"id\":\"id\",\"limit\":{\"context\":42},\"reasoning\":{\"type\":\"both\",\"effort\":{\"valid\":[\"high\"]}},\"modalities\":{\"input\":[\"text\",\"audio\",\"image\"]}}],\"has_more\":true}"
            ) ;invalid?
) ;check-true

(check-report)
