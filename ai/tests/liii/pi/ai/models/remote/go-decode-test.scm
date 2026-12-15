;; %go-decode
;; 校验 Go 模型的协议、成本和输入限制。
;;
;; 语法
;; ----
;; (%go-decode text)
;; 参数
;; ----
;; text 为模型列表的 JSON 响应字符串。
;; 返回值
;; ----
;; 返回完整模型向量，字段缺失或分页未完成时抛错。
(import (scheme base)
  (liii check)
  (liii json)
  (liii pi ai models remote gfcode-go-cn)
) ;import
(check-set-mode! 'report-failed)

(define (invalid? text)
  (catch #t (lambda () (%go-decode text) #f) (lambda args #t))
) ;define
(let ((m (vector-ref (%go-decode "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"id\",\"owned_by\":\"owner\",\"name\":\"Go\",\"api\":\"openai-responses\",\"reasoning\":false,\"thinkingLevelMap\":{\"off\":\"off\"},\"input\":[\"text\"],\"contextWindow\":128,\"maxTokens\":32,\"cost\":{\"input\":1,\"output\":2,\"cacheRead\":0,\"cacheWrite\":1},\"inputLimits\":{\"maxRequestBytes\":42}}]}"
                     ) ;%go-decode
           0
         ) ;vector-ref
      ) ;m
     ) ;
  (check (json-ref m "id") => "id")
  (check (json-ref m "cost" "output") => 2)
  (check (json-ref m "inputLimits" "maxRequestBytes") => 42)
) ;let
(check-true (invalid? "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"id\",\"owned_by\":\"owner\",\"name\":\"Go\",\"reasoning\":false,\"thinkingLevelMap\":{\"off\":\"off\"},\"input\":[\"text\"],\"contextWindow\":128,\"maxTokens\":32,\"cost\":{\"input\":1,\"output\":2,\"cacheRead\":0,\"cacheWrite\":1},\"inputLimits\":{\"maxRequestBytes\":42}}]}"
            ) ;invalid?
) ;check-true
(check-true (invalid? "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"id\",\"owned_by\":\"owner\",\"name\":\"Go\",\"api\":\"openai-responses\",\"reasoning\":false,\"thinkingLevelMap\":{\"off\":\"off\"},\"input\":[\"text\"],\"contextWindow\":128,\"maxTokens\":32,\"cost\":{\"input\":1,\"output\":2,\"cacheRead\":0,\"cacheWrite\":1},\"inputLimits\":{\"maxRequestBytes\":42}}],\"has_more\":true}"
            ) ;invalid?
) ;check-true

(check-report)
