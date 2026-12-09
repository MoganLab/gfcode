;; pi-model-thinking-levels
;; 只列出模型显式映射的思考档位。
;;
;; 语法
;; ----
;; (pi-model-thinking-levels entry)
;;
;; 参数
;; ----
;; entry : list?
;; 模型元数据条目。
;;
;; 返回值
;; ----
;; list?
;; 按统一顺序排列的档位；没有映射时 reasoning 模型使用全部档位。

(import (liii check) (liii pi ai thinking))
(check-set-mode! 'report-failed)
(check (pi-model-thinking-levels '()) => '())
(check (pi-model-thinking-levels '((reasoning . #t))) => pi-thinking-levels)
(check (pi-model-thinking-levels '((reasoning . false))) => '())
(check (pi-model-thinking-levels '((reasoning . #t) (thinkingLevelMap)))
  =>
  pi-thinking-levels
) ;check
(check
  (pi-model-thinking-levels '((reasoning . #t) (thinkingLevelMap (low . "low"))))
  =>
  '("low")
) ;check
(check
  (pi-model-thinking-levels '(("reasoning" . #t)
                              ("thinkingLevelMap"
                               ("high" . null)
                               ("medium" . "low")))
  ) ;pi-model-thinking-levels
  =>
  '("medium")
) ;check
(check
  (pi-model-thinking-levels '((reasoning . #f)
                              (thinkingLevelMap (off . "off") (medium . "low")))
  ) ;pi-model-thinking-levels
  =>
  '("off")
) ;check
;; 高档位遵循同一规则：按统一顺序返回，不要求映射目标与键同名。
(check
  (pi-model-thinking-levels '((reasoning . true)
                              (thinkingLevelMap (max . "high") (xhigh . "low")))
  ) ;pi-model-thinking-levels
  =>
  '("xhigh" "max")
) ;check
(check
  (pi-model-thinking-levels '((reasoning . true)
                              (thinkingLevelMap (xhigh . null) (max . "high")))
  ) ;pi-model-thinking-levels
  =>
  '("max")
) ;check
(check
  (pi-model-thinking-levels '((reasoning . true)
                              (thinkingLevelMap (xhigh . "high")))
  ) ;pi-model-thinking-levels
  =>
  '("xhigh")
) ;check

(check-report)
