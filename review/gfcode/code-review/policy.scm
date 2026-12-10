;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 审查会话的只读约束：不再自己包装 execute-tool-call，而是在会话窗口内
;; 开启 guard 临时叠加层，在默认三层 policy 之上追加“工作区内禁止
;; edit / write”两条内置规则，窗口结束后自动恢复。

(define-library (gfcode code-review policy)
  (import (scheme base)
    (gfcode guard overlay)
  ) ;import
  (export pi-review-with-guard-policy)
  (begin

    (define %review-readonly-rule-ids
      '("block.edit.inside-workspace" "block.write.inside-workspace")
    ) ;define

    ;; 在 thunk 执行期间叠加只读规则；正常返回或抛异常都会恢复原叠加层。
    (define (pi-review-with-guard-policy thunk)
      (sh-guard-with-rule-ids %review-readonly-rule-ids thunk)
    ) ;define

  ) ;begin
) ;define-library
