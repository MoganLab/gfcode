;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode plan-mode policy)
  (import (scheme base) (gfcode guard overlay))
  (export pi-plan-readonly-rule-ids
    pi-plan-push-guard-policy!
    pi-plan-pop-guard-policy!
  ) ;export
  (begin

    (define pi-plan-readonly-rule-ids
      '("block.edit.inside-workspace" "block.write.inside-workspace")
    ) ;define

    ;; 进入 planning 态时叠加只读规则（手动 push，配合 lifecycle 的状态切换）。
    (define (pi-plan-push-guard-policy!)
      (sh-guard-push-rule-ids! pi-plan-readonly-rule-ids)
    ) ;define

    ;; 离开 planning 态时恢复叠加层（手动 pop）。
    (define (pi-plan-pop-guard-policy!)
      (sh-guard-pop-rule-ids!)
    ) ;define

  ) ;begin
) ;define-library
