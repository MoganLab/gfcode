;; pi-request-thinking-params
;; 从同一目录条目解析请求档位与格式。
;;
;; 语法
;; ----
;; (pi-request-thinking-params cfg)
;;
;; 参数
;; ----
;; cfg : 包含 provider、model-id、models-store 和 thinking-level 的请求配置。
;;
;; 返回值
;; ----
;; 返回两个值，分别为目标档位和 compat.thinkingFormat。缺少对应值时返回 #f。
;; 无效的档位映射沿用 pi-model-thinking-target 的错误行为。

(import (scheme base) (liii check) (liii pi ai thinking))
(check-set-mode! 'report-failed)

(define (params model)
  (let ((cfg
          `((provider . "test")
            (model-id . "m")
            (thinking-level . "max")
            (models-store (test (models ,model))))
        ) ;cfg
       ) ;
    (call-with-values (lambda () (pi-request-thinking-params cfg)) list)
  ) ;let
) ;define

(check
  (params '(("id" . "m")
            ("reasoning" . true)
            ("thinkingLevelMap" ("max" . "low"))
            ("compat" ("thinkingFormat" . "output_config.effort")))
  ) ;params
  =>
  '("low" "output_config.effort")
) ;check
(check (params '((id . "m") (reasoning . #t))) => '("max" #f))
(check
  (params '((id . "m") (reasoning . false) (compat (thinkingFormat . "qwen"))))
  =>
  '(#f "qwen")
) ;check
(check (params '((id . "other") (reasoning . #t))) => '(#f #f))

(check-report)
