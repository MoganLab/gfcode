;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai providers anthropic)
  (import (scheme base))
  (export PI_ANTHROPIC_PROVIDER PI_ANTHROPIC_BUILTIN_MODELS)
  (begin

    (define PI_ANTHROPIC_PROVIDER
      '((api . "anthropic-messages")
        (baseUrl . "https://api.anthropic.com")
        (envKeys "ANTHROPIC_API_KEY"))
    ) ;define

    (define %thinking-map
      '("thinkingLevelMap"
        ("low" . "low")
        ("medium" . "medium")
        ("high" . "high")
        ("xhigh" . "xhigh")
        ("max" . "max"))
    ) ;define

    (define PI_ANTHROPIC_BUILTIN_MODELS
      `((("id" . "claude-opus-5-5")
         ("name" . "Claude Opus 5.5")
         ,%thinking-map
         ("baseUrl" . "https://api.anthropic.com")
         ("contextWindow" . 1000000)
         ("maxTokens" . 128000)
         ("reasoning" . #t)
         ("input" "text" "image"))
        (("id" . "claude-sonnet-5-5")
         ("name" . "Claude Sonnet 5.5")
         ,%thinking-map
         ("baseUrl" . "https://api.anthropic.com")
         ("contextWindow" . 1000000)
         ("maxTokens" . 128000)
         ("reasoning" . #t)
         ("input" "text" "image"))
        (("id" . "claude-haiku-5-5")
         ("name" . "Claude Haiku 5.5")
         ,%thinking-map
         ("baseUrl" . "https://api.anthropic.com")
         ("contextWindow" . 1000000)
         ("maxTokens" . 128000)
         ("reasoning" . #t)
         ("input" "text" "image"))
        (("id" . "claude-fable-5-2")
         ("name" . "Claude Fable 5.2")
         ,%thinking-map
         ("baseUrl" . "https://api.anthropic.com")
         ("contextWindow" . 1000000)
         ("maxTokens" . 128000)
         ("reasoning" . #t)
         ("input" "text" "image")))
    ) ;define

  ) ;begin
) ;define-library
