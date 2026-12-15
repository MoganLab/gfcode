;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai providers deepseek)
  (import (scheme base))
  (export PI_DEEPSEEK_PROVIDER)
  (begin
    (define PI_DEEPSEEK_PROVIDER
      '((api . "anthropic-messages")
        (baseUrl . "https://api.deepseek.com/anthropic")
        (envKeys "DEEPSEEK_API_KEY"))
    ) ;define
  ) ;begin
) ;define-library
