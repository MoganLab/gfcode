;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 规划态的写入约束：与 code-review 对齐，不再在 tool_call 里自研 bash
;; 白名单拦截，而是在 planning 态开启 guard 临时叠加层，在默认三层 policy
;; 之上追加“工作区内禁止 edit / write”两条内置规则，状态切换时 pop 恢复。
;; 工作区与其他外部目录不可写，仅系统临时目录可写（与 review 一致）；
;; bash 不再硬拦截，由规划态提示词约束。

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
