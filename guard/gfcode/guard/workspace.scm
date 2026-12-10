;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 额外工作区（add-dir）：outside-workspace（pathPrefixNegate）规则把主 cwd 与
;; 所有 extra workspace 目录都视为"工作区内"。动态参数在作用域内绑定目录列表。

(define-library (gfcode guard workspace)
  (import (scheme base))
  (export sh-guard-extra-workspaces
    sh-guard-with-extra-workspaces
    sh-guard-extra-workspace-prefixes
  ) ;export
  (begin

    (define %extra-workspaces (make-parameter '()))

    (define (sh-guard-extra-workspaces)
      (%extra-workspaces)
    ) ;define

    (define (sh-guard-with-extra-workspaces dirs thunk)
      (parameterize ((%extra-workspaces dirs))
        (thunk)
      ) ;parameterize
    ) ;define

    ;; 把当前 extra workspace 目录用 resolve-fn 解析为前缀列表（过滤非字符串）。
    ;; resolve-fn 由 policy 传入（物理解析在 filter 谓词之外完成）。
    (define (sh-guard-extra-workspace-prefixes resolve-fn)
      (let loop
        ((rest (%extra-workspaces)) (acc '()))
        (cond ((null? rest) (reverse acc))
              ((string? (car rest)) (loop (cdr rest) (cons (resolve-fn (car rest)) acc)))
              (else (loop (cdr rest) acc))
        ) ;cond
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
