;; pi-openai-extra-headers
;; 合并两种 OpenAI 协议每次发送的额外请求头。
;;
;; 语法
;; ----
;; (pi-openai-extra-headers provider config settings [url session-id])
;;
;; 参数
;; ----
;; provider 为供应商标识。config、settings 可提供 headers。
;; Completions 另传 url、session-id 以保留 OpenCode 会话头。
;;
;; 返回值
;; ----
;; 返回额外头关联表，无额外头时返回空列表。此处不应用供应商的模型头规则。
(import (liii check) (liii pi ai api openai-extra-headers))
(check-set-mode! 'report-failed)

(define cfg '((headers ("Model" . "old") ("X" . "x"))))

(define settings '((headers ("model" . "older") ("Y" . "y"))))
(check (pi-openai-extra-headers "gfcode-go-cn" cfg settings)
  =>
  (append (cdar cfg) (cdar settings))
) ;check
(check (pi-openai-extra-headers "other" '() #f) => '())
(check (pi-openai-extra-headers "opencode" '() '() "https://example.invalid" "session")
  =>
  '(("x-opencode-session" . "session"))
) ;check
(check (pi-openai-extra-headers "opencode" '() '()) => '())

(check-report)
