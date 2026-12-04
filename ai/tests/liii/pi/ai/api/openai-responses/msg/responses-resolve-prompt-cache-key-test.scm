;; responses-resolve-prompt-cache-key
;; 所有 Responses 端点使用稳定的路由键，不暴露路径或提示原文。
;;
;; 语法
;; ----
;; (responses-resolve-prompt-cache-key base-url session-id [system-instruction])
;;
;; 参数
;; ----
;; base-url 是端点地址；session-id 和系统提示均可为空。
;;
;; 返回值
;; ----
;; 返回 64 字符的摘要。会话标识优先，没有标识时按系统提示分组。

(import (scheme base) (liii check) (liii pi ai api openai-responses msg))

(check-set-mode! 'report-failed)

(let* ((official "https://api.openai.com/v1")
       (proxy "https://example.org/v1")
       (path (string-append (make-string 80 #\x) "/session"))
       (key (responses-resolve-prompt-cache-key proxy path))
      ) ;
  (check (string? key) => #t)
  (check (responses-resolve-prompt-cache-key official path) => key)
  (check (equal? key (responses-resolve-prompt-cache-key proxy (string-append path "2")))
    =>
    #f
  ) ;check
  (check (responses-resolve-prompt-cache-key proxy path "changed instructions")
    =>
    key
  ) ;check
  (check (string-length (responses-resolve-prompt-cache-key proxy #f)) => 64)
  (check (responses-resolve-prompt-cache-key proxy #f "a")
    =>
    (responses-resolve-prompt-cache-key proxy "" "a")
  ) ;check
  (check (equal? (responses-resolve-prompt-cache-key proxy #f "a")
           (responses-resolve-prompt-cache-key proxy #f "b")
         ) ;equal?
    =>
    #f
  ) ;check
) ;let*

(check-report)
