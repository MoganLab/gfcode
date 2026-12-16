;; anthropic-inject-thinking
;; 按思考级别向 Anthropic 请求体注入 thinking 配置。
;;
;; 语法
;; ----
;; (anthropic-inject-thinking req-body level [format])
;;
;; 参数
;; ----
;; req-body : alist
;; Anthropic 请求体，可包含 max_tokens 等字段。
;; level : string
;; off、minimal、low、medium、high、xhigh 或 max。
;; format : string 或 #f
;; 来自目录的 compat.thinkingFormat，默认 #f。
;;
;; 返回值
;; ----
;; alist
;; 注入 thinking 配置后的请求体；level 为 off 时返回原请求体。
;;
;; - 格式为 output_config.effort 时只发送对应档位，保持 max_tokens。
;; - 自适应思考模型（见 anthropic-adaptive-thinking-model?）：注入
;;   thinking = {"type": "adaptive", "display": "summarized"} 与
;;   output_config = {"effort": ...}；max_tokens 不变。
;; - 其他模型：注入 thinking = {"type": "enabled", "budget_tokens": N}；
;;   max_tokens 小于或等于预算时提升为 budget_tokens + 4096。
;; 其他字段及其相对顺序保持不变。

(import (liii check) (liii pi ai api anthropic-messages thinking))

(check-set-mode! 'report-failed)

;; off 时不注入
(let* ((body '(("model" . "claude-3-7-sonnet") ("max_tokens" . 8192)))
       (res (anthropic-inject-thinking body "off"))
      ) ;
  (check-false (assoc "thinking" res))
) ;let*

;; low 时注入 thinking 并保持 max_tokens (8192 > 2048)
(let* ((body '(("model" . "claude-3-7-sonnet") ("max_tokens" . 8192)))
       (res (anthropic-inject-thinking body "low"))
      ) ;
  (check-true (pair? (assoc "thinking" res)))
  (let ((th (cdr (assoc "thinking" res))))
    (check (cdr (assoc "type" th)) => "enabled")
    (check (cdr (assoc "budget_tokens" th)) => 2048)
  ) ;let
  (check (cdr (assoc "max_tokens" res)) => 8192)
) ;let*

;; high 时自动提升过小的 max_tokens
(let* ((body '(("model" . "claude-3-7-sonnet") ("max_tokens" . 8192)))
       (res (anthropic-inject-thinking body "high"))
      ) ;
  (check (cdr (assoc "max_tokens" res)) => (+ 16384 4096))
) ;let*

;; 提升 max_tokens 时保持其他字段及 entry 顺序
(let* ((body '(("model" . "claude-3-7-sonnet")
               ("max_tokens" . 1024)
               ("temperature" . 0))
       ) ;body
       (res (anthropic-inject-thinking body "low"))
      ) ;
  (check (map car res) => '("thinking" "model" "max_tokens" "temperature"))
  (check (cdr (assoc "max_tokens" res)) => (+ 2048 4096))
  (check (cdr (assoc "temperature" res)) => 0)
) ;let*

;; 自适应思考模型：adaptive + effort，不改 max_tokens
(let* ((body '(("model" . "claude-opus-5-5") ("max_tokens" . 8192)))
       (res (anthropic-inject-thinking body "high"))
       (th (cdr (assoc "thinking" res)))
       (oc (cdr (assoc "output_config" res)))
      ) ;
  (check (cdr (assoc "type" th)) => "adaptive")
  (check (cdr (assoc "display" th)) => "summarized")
  (check-false (assoc "budget_tokens" th))
  (check (cdr (assoc "effort" oc)) => "high")
  (check (cdr (assoc "max_tokens" res)) => 8192)
  (check (map car res) => '("thinking" "output_config" "model" "max_tokens"))
) ;let*

;; 自适应编码器不推断 minimal 的 effort 值
(let* ((body '(("model" . "claude-haiku-5-5") ("max_tokens" . 1024)))
       (res (anthropic-inject-thinking body "minimal"))
      ) ;
  (check res => body)
) ;let*

;; 自适应思考模型：off 时不注入 thinking 与 output_config
(let* ((body '(("model" . "claude-sonnet-5-5") ("max_tokens" . 8192)))
       (res (anthropic-inject-thinking body "off"))
      ) ;
  (check res => body)
) ;let*

;; 编码器不再根据相似型号改写已解析的目标。
(let ((effort-of
        (lambda (model)
          (let ((res (anthropic-inject-thinking (list (cons "model" model) (cons "max_tokens" 8192))
                       "xhigh"
                     ) ;anthropic-inject-thinking
                ) ;res
               ) ;
            (cdr (assoc "effort" (cdr (assoc "output_config" res))))
          ) ;let
        ) ;lambda
      ) ;effort-of
     ) ;
  (check (effort-of "claude-opus-4-6") => "xhigh")
  (check (effort-of "claude-opus-4-8") => "xhigh")
) ;let

;; Anthropic 兼容端点的非 Claude 模型保持 budget_tokens
(let* ((body '(("model" . "deepseek-v4-pro") ("max_tokens" . 8192)))
       (res (anthropic-inject-thinking body "medium"))
       (th (cdr (assoc "thinking" res)))
      ) ;
  (check (cdr (assoc "type" th)) => "enabled")
  (check (cdr (assoc "budget_tokens" th)) => 8192)
  (check-false (assoc "output_config" res))
) ;let*

;; 目录声明格式即可使用 effort，模型 ID 任意。
(let ((body '(("model" . "custom") ("max_tokens" . 4096))))
  (for-each
    (lambda (level)
      (check (anthropic-inject-thinking body level "output_config.effort")
        =>
        (cons `("output_config" ("effort" . ,level)) body)
      ) ;check
    ) ;lambda
    '("low" "medium" "high" "xhigh" "max")
  ) ;for-each
  (check (anthropic-inject-thinking body "off" "output_config.effort") => body)
  (check (anthropic-inject-thinking body "minimal" "output_config.effort")
    =>
    body
  ) ;check
) ;let

;; 仅凭名称不能选择 effort 格式。
(for-each
  (lambda (id)
    (let ((body `(("model" . ,id) ("max_tokens" . 4096))))
      (check (anthropic-inject-thinking body "low")
        =>
        (cons '("thinking" ("type" . "enabled") ("budget_tokens" . 2048)) body)
      ) ;check
    ) ;let
  ) ;lambda
  '("MiniMax-M3.1-Flash" "MiniMax-M4")
) ;for-each

(check-report)
