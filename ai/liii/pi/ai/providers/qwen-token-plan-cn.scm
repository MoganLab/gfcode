;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 阿里云百炼 QwenCloud Token Plan 团队订阅（中国区）
(define-library (liii pi ai providers qwen-token-plan-cn)
  (import (scheme base))
  (export PI_QWEN_TOKEN_PLAN_CN_PROVIDER PI_QWEN_TOKEN_PLAN_CN_QUOTA_ERROR)
  (begin
    (define PI_QWEN_TOKEN_PLAN_CN_PROVIDER
      '((api . "openai-completions")
        (baseUrl
          . "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1")
        (envKeys "QWEN_TOKEN_PLAN_TEAM_CN_API_KEY" "QWEN_TOKEN_PLAN_CN_API_KEY"))
    ) ;define

    (define (PI_QWEN_TOKEN_PLAN_CN_QUOTA_ERROR status-code body-str)
      #f
    ) ;define
  ) ;begin
) ;define-library
