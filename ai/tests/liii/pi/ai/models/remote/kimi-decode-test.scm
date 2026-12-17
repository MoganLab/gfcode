;; %kimi-decode
;; Kimi 列表统一采用供应商规格。
;;
;; 语法
;; ----
;; (%kimi-decode text)
;; 参数
;; ----
;; text 为模型列表的 JSON 响应字符串。
;; 返回值
;; ----
;; 返回模型向量，缺少模型 ID 或分页未完成时抛错。
(import (scheme base)
  (liii check)
  (liii json)
  (liii pi ai thinking)
  (liii pi ai models remote kimi-coding)
) ;import
(check-set-mode! 'report-failed)

(define (invalid? text)
  (catch #t (lambda () (%kimi-decode text) #f) (lambda args #t))
) ;define
(let ((rows (%kimi-decode "{\"data\":[{\"id\":\"first\",\"display_name\":\"First\",\"limit\":{\"context\":42},\"reasoning\":{\"type\":\"none\"},\"modalities\":{\"input\":[\"text\"]}},{\"id\":\"second\"}]}"
            ) ;%kimi-decode
      ) ;rows
     ) ;
  (check (json-ref rows 0 "name") => "First")
  (check (json-ref rows 1 "name") => "second")
  (for-each (lambda (m)
              (check (json-ref m "input") => #("text" "image"))
              (check (json-ref m "contextWindow") => 1048576)
              (check (json-ref m "maxTokens") => 131072)
              (check (pi-model-thinking-levels m) => '("low" "high" "max"))
            ) ;lambda
    (vector->list rows)
  ) ;for-each
) ;let
(check-true (invalid? "{\"data\":[{}]}"))
(check-true (invalid? "{\"data\":[{\"id\":\"id\"}],\"has_more\":true}"))

(check-report)
