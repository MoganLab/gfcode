;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License

(define-library (liii pi ai api openai-responses thinking)
  (import (scheme base)
    (liii pi ai thinking)
    (only (liii pi ai api openai-completions thinking) openai-resolve-model-entry)
  ) ;import
  (export responses-resolve-model-entry responses-thinking-request-params)
  (begin
    (define responses-resolve-model-entry openai-resolve-model-entry)

    (define (%val obj key default)
      (let ((p (and (pair? obj) (or (assoc key obj) (assoc (string->symbol key) obj)))))
        (if p (cdr p) default)
      ) ;let
    ) ;define

    (define (responses-thinking-request-params model level)
      (let* ((target (and (pi-model-supports-reasoning? model)
                       (pi-model-thinking-target model level)
                     ) ;and
             ) ;target
             (compat (%val model "compat" '()))
            ) ;
        ;; 没有显式关闭编码时使用服务端默认值，不发送非法 effort="off"。
        (if
          (and target
            (not (and (equal? target "off") (null? (%val model "thinkingLevelMap" '()))))
            (equal? (%val compat "thinkingFormat" "openai") "openai")
            (pi-json-true? (%val compat "supportsReasoningEffort" #t))
          ) ;and
          (list
            (list "reasoning"
              (cons "effort" target)
              (cons "summary" (if (equal? level "off") "none" "auto"))
            ) ;list
          ) ;list
          '()
        ) ;if
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
