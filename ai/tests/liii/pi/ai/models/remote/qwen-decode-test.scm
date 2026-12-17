;; %qwen-decode
;; 读取 Qwen 模型标识，协议、地址和统一规格由本地定义。
;;
;; 语法
;; ----
;; (%qwen-decode text)
;; 参数
;; ----
;; text 为模型列表的 JSON 响应字符串。
;; 返回值
;; ----
;; 返回完整模型向量，字段缺失或分页未完成时抛错。
(import (scheme base)
  (liii check)
  (liii json)
  (liii pi ai thinking)
  (liii pi ai models remote qwen-token-plan-cn)
) ;import
(check-set-mode! 'report-failed)

(define (invalid? text)
  (catch #t (lambda () (%qwen-decode text) #f) (lambda args #t))
) ;define
(let ((m (vector-ref (%qwen-decode "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"id\",\"owned_by\":\"owner\",\"api\":\"ignored\",\"baseUrl\":\"ignored\"}]}"
                     ) ;%qwen-decode
           0
         ) ;vector-ref
      ) ;m
     ) ;
  (check (pi-model-thinking-levels m) => '("off" "low" "medium" "xhigh"))
  (check (json-ref m "contextWindow") => 1000000)
  (check (json-ref m "maxTokens") => 131072)
  (check (json-ref m "input") => #("text" "image"))
  (check (json-ref m "id") => "id")
  (check (json-ref m "compat" "thinkingFormat") => "qwen")
  (check (json-ref m "api") => "openai-completions")
  (check (json-ref m "baseUrl")
    =>
    "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1"
  ) ;check
) ;let
(check-true (invalid? "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"owned_by\":\"owner\",\"api\":\"ignored\",\"baseUrl\":\"ignored\"}]}"
            ) ;invalid?
) ;check-true
(check-true (invalid? "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"id\",\"owned_by\":\"owner\",\"api\":\"ignored\",\"baseUrl\":\"ignored\"}],\"has_more\":true}"
            ) ;invalid?
) ;check-true

(define (levels id)
  (let ((rows
          (%qwen-decode
            (json->string `(("object" . "list")
                            ("data"
                             . #((("object" . "model")
                                  ("id" . ,id)
                                  ("owned_by" . "system")
                                  ("reasoning" . false)
                                  ("thinkingLevelMap" ("max" . "bad")))
                               ) ;#
                            ))
            ) ;json->string
          ) ;%qwen-decode
        ) ;rows
       ) ;
    (pi-model-thinking-levels (vector-ref rows 0))
  ) ;let
) ;define
(check (levels "qwen4-max") => '("off" "low" "medium" "xhigh"))
(check (levels "qwen3.8-max") => '("off" "low" "medium" "xhigh"))
(check (levels "qwen3.8-flash") => '("off" "low" "medium" "xhigh"))

(check-report)
