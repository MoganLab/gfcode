;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai providers kimi-coding)
  (import (scheme base) (liii pi ai providers quota))
  (export PI_KIMI_CODING_PROVIDER PI_KIMI_CODING_QUOTA_ERROR)
  (begin
    ;; oauth 登记订阅 OAuth 登录方式（RFC 8628 设备码），供 /login 选择器识别。
    (define PI_KIMI_CODING_PROVIDER
      '((api . "openai-completions")
        (baseUrl . "https://api.kimi.com/coding/v1")
        (envKeys "KIMI_API_KEY")
        (oauth . "kimi-code"))
    ) ;define

    ;; HTTP 403/429 按 error.type 识别订阅额度耗尽，普通限流不命中。
    (define (PI_KIMI_CODING_QUOTA_ERROR status-code body-str)
      (pi-quota-error-result status-code
        body-str
        '(("exceeded_current_quota_error" . "quota"))
      ) ;pi-quota-error-result
    ) ;define
  ) ;begin
) ;define-library
