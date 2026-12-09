;; pi-request-thinking-target
;; 从当前请求配置解析协议目标。
;;
;; 语法
;; ----
;; (pi-request-thinking-target cfg)
;;
;; 参数
;; ----
;; cfg : 配置，包含 provider、model-id、models-store 和 thinking-level。
;;
;; 返回值
;; ----
;; string? 或 #f。不发送思考字段时返回 #f。

(import (liii check)
  (liii pi ai thinking)
  (liii pi ai api google-generative-ai thinking)
  (liii pi ai api anthropic-messages thinking)
) ;import

(check-set-mode! 'report-failed)

(define cfg
  '((provider . "test")
    (model-id . "m")
    (thinking-level . "max")
    (models-store (test (models ((id . "m")
                                 (reasoning . true)
                                 (thinkingLevelMap (max . "low")))))))
) ;define

(define target (pi-request-thinking-target cfg))
(check target => "low")
(check (gemini-inject-thinking-config '() target)
  =>
  '(("generationConfig"
     ("thinkingConfig" ("includeThoughts" . #t) ("thinkingLevel" . "LOW"))))
) ;check
(check
  (cdr
    (assoc "effort"
      (cdr
        (assoc "output_config"
          (anthropic-inject-thinking '(("model" . "claude-opus-4-6")) target)
        ) ;assoc
      ) ;cdr
    ) ;assoc
  ) ;cdr
  =>
  "low"
) ;check
(check (pi-request-thinking-target '((provider . "missing"))) => #f)

(check-report)
