;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
(define-library (liii pi ai api openai-tool-arguments)
  (import (scheme base) (liii json))
  (export openai-parse-tool-arguments)
  (begin
    ;; 只在参数完整后调用。空白输入返回 EOF 而不抛异常，须显式映射为 {}。
    (define (openai-parse-tool-arguments raw)
      (cond
       ((string? raw)
        (let ((parsed (catch #t (lambda () (string->json raw)) (lambda _ '()))))
          (if (eof-object? parsed) '(()) parsed)
        ) ;let
       ) ;
       ((pair? raw) raw)
       (else '())
      ) ;cond
    ) ;define
  ) ;begin
) ;define-library
