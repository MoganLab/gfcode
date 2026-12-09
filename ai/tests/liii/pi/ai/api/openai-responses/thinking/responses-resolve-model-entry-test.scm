;; responses-resolve-model-entry
;; 定位 Responses 请求对应的原始条目。
;;
;; 语法
;; ----
;; (responses-resolve-model-entry store provider id)
;;
;; 参数
;; ----
;; store : list? 模型目录。
;; provider : string? 网关。
;; id : string? 模型 ID。
;;
;; 返回值
;; ----
;; list? 或 #f。未命中时返回 #f。

(import (liii check) (liii pi ai api openai-responses thinking))

(check-set-mode! 'report-failed)

(define store '((p (models ((id . "m"))))))
(check (responses-resolve-model-entry store "p" "m") => '((id . "m")))
(check (responses-resolve-model-entry store "q" "m") => #f)

(check-report)
