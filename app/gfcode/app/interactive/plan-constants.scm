;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; plan-mode 跨域共享常量：执行回看“暂停”后，前台以该哨兵作为 /plan 的
;; 正文提交，plan-mode lifecycle 据此识别重新规划意图。放在 app 域使
;; plan 域（依赖 app）与 app 域共用同一份定义，避免重复与不一致。
(define-library (gfcode app interactive plan-constants)
  (export plan-replan-arg plan-md-path?)
  (import (scheme base) (liii string) (only (srfi srfi-13) string-suffix?))
  (begin
    (define plan-replan-arg "__plan-mode:replan__")

    (define (plan-md-path? raw)
      (let ((trimmed (and (string? raw) (string-trim-both raw))))
        (and trimmed (string-suffix? ".md" trimmed) (> (string-length trimmed) 3))
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
