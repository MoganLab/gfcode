;; pi-model-thinking-target
;; 查找统一档位的协议目标。无映射时 reasoning 模型返回同名档位。
;;
;; 语法
;; ----
;; (pi-model-thinking-target model level)
;;
;; 参数
;; ----
;; model : list? 模型条目。
;; level : string? 统一档位。
;;
;; 返回值
;; ----
;; string? 或 #f。非空映射必须是字符串，否则报告配置错误。

(import (scheme base) (liii check) (liii pi ai thinking))

(check-set-mode! 'report-failed)

(check
  (pi-model-thinking-target '((reasoning . true)
                              (thinkingLevelMap (xhigh . "low")))
    "xhigh"
  ) ;pi-model-thinking-target
  =>
  "low"
) ;check
(check (pi-model-thinking-target '((reasoning . true)) "max") => "max")
(check
  (guard (e (else 'invalid))
    (pi-model-thinking-target '((reasoning . true)
                                (thinkingLevelMap (max . 42)))
      "max"
    ) ;pi-model-thinking-target
  ) ;guard
  =>
  'invalid
) ;check

(check-report)
