;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai models defaults)
  (import (scheme base)
    (only (liii pi ai providers registry) pi-provider-catalog?)
  ) ;import
  (export PI_DEFAULT_PROVIDER pi-provider-default-model)
  (begin
    (define PI_DEFAULT_PROVIDER "deepseek")

    (define (pi-provider-default-model provider)
      (let ((p (if (symbol? provider) (symbol->string provider) provider)))
        (cond ((equal? p "all-in-one") "fast")
              ((equal? p "anthropic") "claude-opus-5-5")
              ((pi-provider-catalog? p) #f)
              ((equal? p "glm") "glm-5.3")
              ((or (equal? p "zai-coding-cn") (equal? p "zai")) "glm-5.3")
              ((or (equal? p "minimax") (equal? p "minimax-cn")) "MiniMax-M3.1-Flash")
              ((equal? p "ollama") "qwen2.5-coder:latest")
              ((or (equal? p "opencode") (equal? p "opencode-go")) "deepseek-v4.1-flash")
              (else "gemini-3.8-flash")
        ) ;cond
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
