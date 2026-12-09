;; responses-thinking-request-params
;; 生成 Responses API 的 reasoning 字段。
;;
;; 语法
;; ----
;; (responses-thinking-request-params model level)
;;
;; 参数
;; ----
;; model : list? 模型条目。
;; level : string? 统一档位。
;;
;; 返回值
;; ----
;; list? 仅在有映射时返回 reasoning 字段。

(import (liii check) (liii pi ai api openai-responses thinking))

(check-set-mode! 'report-failed)

(define model
  '((reasoning . true)
    (thinkingLevelMap (medium . "low")
      (xhigh . "high")
      (max . null)
      (off . "none")))
) ;define
(check (responses-thinking-request-params model "medium")
  =>
  '(("reasoning" ("effort" . "low") ("summary" . "auto")))
) ;check
(check (responses-thinking-request-params model "xhigh")
  =>
  '(("reasoning" ("effort" . "high") ("summary" . "auto")))
) ;check
(check (responses-thinking-request-params model "off")
  =>
  '(("reasoning" ("effort" . "none") ("summary" . "none")))
) ;check
(check (responses-thinking-request-params model "max") => '())
(check (responses-thinking-request-params model "high") => '())
(check (responses-thinking-request-params '((reasoning . true)) "off") => '())
(check
  (responses-thinking-request-params '((reasoning . false)
                                       (thinkingLevelMap (off . "none")))
    "off"
  ) ;responses-thinking-request-params
  =>
  '()
) ;check

(check-report)
