;; responses-resolve-prompt-cache-key
;; 与 pi 一致，以会话记录的 id 为缓存键。
;;
;; 语法
;; ----
;; (responses-resolve-prompt-cache-key base-url session-id)
;;
;; 参数
;; ----
;; base-url 是端点地址；session-id 是会话标识，而非路径。
;;
;; 返回值
;; ----
;; 会话标识的前 64 个字符；无标识时返回 #f。

(import (scheme base) (liii check) (liii pi ai api openai-responses msg))
(check-set-mode! 'report-failed)
(check (responses-resolve-prompt-cache-key "https://example.org" "session-1")
  =>
  "session-1"
) ;check
(check (responses-resolve-prompt-cache-key "https://api.openai.com/v1" #f)
  =>
  #f
) ;check
(check (responses-resolve-prompt-cache-key "https://example.org" "") => #f)
(check (responses-resolve-prompt-cache-key #f (make-string 80 #\x))
  =>
  (make-string 64 #\x)
) ;check

(check-report)
