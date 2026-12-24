;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 思考级别与模型元数据查询：按 models-store 目录条目判断模型能力。
(define-library (liii pi code config thinking)
  (import (scheme base)
    (liii pi ai models)
    (liii pi ai thinking)
    (liii pi code config settings)
  ) ;import
  (export %model-supports-thinking?
    pi-model-supports-thinking?
    pi-model-available-thinking-levels
  ) ;export
  (begin

    (define (%model-supports-thinking? models-store provider model-id)
      (let ((model
              (find (lambda (entry) (equal? (json-dict-ref entry "id" #f) model-id))
                (pi-catalog-provider-models models-store provider)
              ) ;find
            ) ;model
           ) ;
        (if model (pi-model-supports-reasoning? model) #t)
      ) ;let
    ) ;define

    (define (pi-model-supports-thinking? models-store provider model-id)
      (%model-supports-thinking? models-store provider model-id)
    ) ;define

    (define (pi-model-available-thinking-levels models-store provider model-id)
      (let ((model
              (find (lambda (entry) (equal? (json-dict-ref entry "id" #f) model-id))
                (pi-catalog-provider-models models-store provider)
              ) ;find
            ) ;model
           ) ;
        (if model (pi-model-thinking-levels model) '())
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
