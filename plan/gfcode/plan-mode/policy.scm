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

    (define (pi-plan-push-guard-policy!)
      (sh-guard-push-rule-ids! pi-plan-readonly-rule-ids)
    ) ;define

    (define (pi-plan-pop-guard-policy!)
      (sh-guard-pop-rule-ids!)
    ) ;define

  ) ;begin
) ;define-library
