;; responses-build-headers
;; 返回请求头列表，自定义头中的 ${API_KEY} 替换为当前值。
;;
;; 语法
;; ----
;; (responses-build-headers api-key [extra-headers session-id provider url])
;;
;; 参数
;; ----
;; api-key 是测试密钥，可提供额外请求头覆盖默认值。
;;
;; 返回值
;; ----
;; 返回请求头列表，自定义头中的 ${API_KEY} 替换为当前值。

(import (scheme base) (liii check) (liii pi ai api openai-responses request))

(check-set-mode! 'report-failed)

(let ((headers (responses-build-headers "fixture" '(("authorization"
                                                     . "Custom ${API_KEY}")))
      ) ;headers
     ) ;
  (check (assoc "Authorization" headers) => #f)
  (check (cdr (assoc "authorization" headers)) => "Custom fixture")
) ;let

(let ((h (responses-build-headers #f
           '(("SESSION-ID" . "custom"))
           "sid"
           "local"
           "https://example.org"
         ) ;responses-build-headers
      ) ;h
     ) ;
  (check (assoc "session-id" h) => #f)
  (check (cdr (assoc "SESSION-ID" h)) => "custom")
  (check (cdr (assoc "x-client-request-id" h)) => "sid")
) ;let
(let ((h (responses-build-headers #f '() "sid" "openrouter" "https://example.org")))
  (check (cdr (assoc "x-session-id" h)) => "sid")
  (check (assoc "x-client-request-id" h) => #f)
) ;let

(check-report)
