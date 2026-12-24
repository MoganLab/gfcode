;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai providers zai-coding-cn)
  (import (scheme base) (liii pi ai providers quota))
  (export PI_ZAI_CODING_CN_PROVIDER
    PI_ZAI_CODING_CN_BUILTIN_MODELS
    PI_ZAI_CODING_CN_QUOTA_ERROR
  ) ;export
  (begin

    (define PI_ZAI_CODING_CN_PROVIDER
      '((api . "openai-completions")
        (baseUrl . "https://open.bigmodel.cn/api/coding/paas/v4")
        (envKeys "ZAI_CODING_CN_API_KEY" "ZAI_API_KEY" "GLM_API_KEY"
          "ZHIPU_API_KEY"))
    ) ;define

    (define (PI_ZAI_CODING_CN_QUOTA_ERROR status-code body-str)
      (pi-quota-error-result status-code
        body-str
        '(("1308" . "five-hour")
          ("1310" . "weekly")
          ("1311" . "model-permission"))
      ) ;pi-quota-error-result
    ) ;define

    (define %thinking-map
      '("thinkingLevelMap" ("low" . "low") ("high" . "high") ("max" . "max"))
    ) ;define

    (define PI_ZAI_CODING_CN_BUILTIN_MODELS
      `((("id" . "glm-4.6v")
         ("name" . "GLM-4.6V")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 128000)
         ("maxTokens" . 32768)
         ("reasoning" . #t)
         ("input" "text" "image"))
        (("id" . "glm-4.7")
         ("name" . "GLM-4.7")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 204800)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text"))
        (("id" . "glm-5-turbo")
         ("name" . "GLM-5-Turbo")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 200000)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text"))
        (("id" . "glm-5.1")
         ("name" . "GLM-5.1")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 200000)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text"))
        (("id" . "glm-5.2")
         ("name" . "GLM-5.2")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 1000000)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text"))
        (("id" . "glm-5.2-highspeed")
         ("name" . "GLM-5.2 Highspeed")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 1000000)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text"))
        (("id" . "glm-5.3")
         ("name" . "GLM-5.3")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 1000000)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text"))
        (("id" . "glm-5.3-flash")
         ("name" . "GLM-5.3-Flash")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 1000000)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text" "image"))
        (("id" . "glm-5.3-highspeed")
         ("name" . "GLM-5.3 Highspeed")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 1000000)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text"))
        (("id" . "glm-5v-turbo")
         ("name" . "GLM-5V-Turbo")
         ,%thinking-map
         ("baseUrl" . "https://open.bigmodel.cn/api/coding/paas/v4")
         ("contextWindow" . 200000)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text" "image")))
    ) ;define

  ) ;begin
) ;define-library
