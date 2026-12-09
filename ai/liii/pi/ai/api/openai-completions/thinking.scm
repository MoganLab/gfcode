;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License

(define-library (liii pi ai api openai-completions thinking)
  (import (scheme base)
    (liii list)
    (liii pi ai thinking)
    (liii pi ai models catalog)
  ) ;import
  (export openai-resolve-model-entry openai-thinking-request-params)
  (begin
    (define (%val obj key default)
      (let ((p (and (pair? obj) (or (assoc key obj) (assoc (string->symbol key) obj)))))
        (if p (cdr p) default)
      ) ;let
    ) ;define

    (define (openai-resolve-model-entry models-store provider model-id)
      (and provider
        (string? model-id)
        (find (lambda (model) (equal? model-id (%val model "id" #f)))
          (pi-catalog-provider-models models-store provider)
        ) ;find
      ) ;and
    ) ;define

    (define (openai-thinking-request-params model level)
      (let* ((target (and (pi-model-supports-reasoning? model)
                       (pi-model-thinking-target model level)
                     ) ;and
             ) ;target
             (compat (%val model "compat" '()))
             (format (%val compat "thinkingFormat" "openai"))
             (effort
               (if (and target (pi-json-true? (%val compat "supportsReasoningEffort" #t)))
                 (list (cons "reasoning_effort" target))
                 '()
               ) ;if
             ) ;effort
             (off? (equal? level "off"))
            ) ;
        (cond ((not target) '())
              ((equal? format "openai") effort)
              ((equal? format "deepseek")
               (cons (list "thinking" (cons "type" (if off? "disabled" "enabled")))
                 (if off? '() effort)
               ) ;cons
              ) ;
              ((equal? format "qwen")
               (cons (cons "enable_thinking" (not off?)) (if off? '() effort))
              ) ;
              (else '())
        ) ;cond
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
