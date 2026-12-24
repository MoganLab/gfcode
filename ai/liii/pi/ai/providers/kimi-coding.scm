;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai providers kimi-coding)
  (import (scheme base) (liii pi ai providers quota))
  (export PI_KIMI_CODING_PROVIDER PI_KIMI_CODING_QUOTA_ERROR)
  (begin
    (define PI_KIMI_CODING_PROVIDER
      '((api . "openai-completions")
        (baseUrl . "https://api.kimi.com/coding/v1")
        (envKeys "KIMI_API_KEY")
        (oauth . "kimi-code"))
    ) ;define

    (define (PI_KIMI_CODING_QUOTA_ERROR status-code body-str)
      (pi-quota-error-result status-code
        body-str
        '(("exceeded_current_quota_error" . "quota"))
      ) ;pi-quota-error-result
    ) ;define
  ) ;begin
) ;define-library
