;; pi-endpoint-with-model-query
;; 为 gfcode-go-cn 最终操作端点移除全部 model 查询参数。
;;
;; 语法
;; ----
;; (pi-endpoint-with-model-query url provider model-id)
;;
;; 参数
;; ----
;; url : string
;; provider : string | #f
;; model-id : string
;;
;; 返回值
;; ----
;; 返回 URL 字符串；仅目标 provider 会移除 model 查询参数，模型 ID 不写入 URL。
(import (scheme base) (liii check) (liii uri) (liii pi ai api endpoint-query))

(check-set-mode! 'report-failed)

(check (pi-endpoint-with-model-query "https://example.test/team/gfcode/v1/responses?x=1&model=old&model=older"
         "gfcode-go-cn"
         "model-v2"
       ) ;pi-endpoint-with-model-query
  =>
  "https://example.test/team/gfcode/v1/responses?x=1"
) ;check
(check (pi-endpoint-with-model-query "https://example.test/v1/chat/completions"
         "gfcode-go-cn"
         "a&b"
       ) ;pi-endpoint-with-model-query
  =>
  "https://example.test/v1/chat/completions"
) ;check
(check (pi-endpoint-with-model-query "https://example.test/v1/chat/completions?x=1&model=keep"
         "other-provider"
         "a&b"
       ) ;pi-endpoint-with-model-query
  =>
  "https://example.test/v1/chat/completions?x=1&model=keep"
) ;check

(check-report)
