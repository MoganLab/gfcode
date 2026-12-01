;; responses-resolve-prompt-cache-key
;; 对官方端点返回会话缓存键；第三方端点不启用。
;;
;; 语法
;; ----
;; (responses-resolve-prompt-cache-key base-url session-id)
;;
;; 参数
;; ----
;; base-url 是服务地址，session-id 是会话标识。
;;
;; 返回值
;; ----
;; 对官方端点返回会话缓存键；第三方端点不启用。

(import (scheme base) (liii check) (liii pi ai api openai-responses msg))

(check-set-mode! 'report-failed)

(check (responses-resolve-prompt-cache-key "https://api.openai.com/v1" "abc")
  =>
  "abc"
) ;check
(check (responses-resolve-prompt-cache-key "https://example.org/v1" "abc")
  =>
  #f
) ;check

(check-report)
