;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai providers minimax-cn)
  (import (scheme base) (liii pi ai providers quota))
  (export PI_MINIMAX_CN_PROVIDER
    PI_MINIMAX_CN_BUILTIN_MODELS
    PI_MINIMAX_CN_QUOTA_ERROR
  ) ;export
  (begin

    (define PI_MINIMAX_CN_PROVIDER
      '((api . "anthropic-messages")
        (baseUrl . "https://api.minimaxi.com/anthropic")
        (envKeys "MINIMAX_CN_API_KEY" "MINIMAX_API_KEY"))
    ) ;define

    (define (PI_MINIMAX_CN_QUOTA_ERROR status-code body-str)
      (if (or (= status-code 429) (= status-code 403))
        (let* ((fields (pi-quota-json-fields body-str))
               (msg (cdr fields))
               (hit
                 (pi-quota-match-codes (list (or (pi-quota-message-trailing-code msg) ""))
                   '(("2067" . "five-hour"))
                 ) ;pi-quota-match-codes
               ) ;hit
              ) ;
          (if (pair? hit) (pi-quota-limit (cdr hit) (car hit) msg) #f)
        ) ;let*
        #f
      ) ;if
    ) ;define

    (define %thinking-map
      '("thinkingLevelMap"
        ("low" . "low")
        ("medium" . "medium")
        ("high" . "high")
        ("xhigh" . "xhigh")
        ("max" . "max"))
    ) ;define

    (define PI_MINIMAX_CN_BUILTIN_MODELS
      `((("id" . "MiniMax-M4")
         ("name" . "MiniMax M4")
         ,%thinking-map
         ("baseUrl" . "https://api.minimax.cn/anthropic")
         ("contextWindow" . 1000000)
         ("maxTokens" . 262144)
         ("reasoning" . #t)
         ("input" "text" "image"))
        (("id" . "MiniMax-M3.1-Flash")
         ("name" . "MiniMax-M3.1-Flash")
         ,%thinking-map
         ("baseUrl" . "https://api.minimaxi.com/anthropic")
         ("contextWindow" . 1000000)
         ("maxTokens" . 262144)
         ("reasoning" . #t)
         ("input" "text"))
        (("id" . "MiniMax-M3")
         ("name" . "MiniMax-M3")
         ,%thinking-map
         ("baseUrl" . "https://api.minimaxi.com/anthropic")
         ("contextWindow" . 1048576)
         ("maxTokens" . 262144)
         ("reasoning" . #t)
         ("input" "text" "image"))
        (("id" . "MiniMax-M2.7")
         ("name" . "MiniMax-M2.7")
         ,%thinking-map
         ("baseUrl" . "https://api.minimaxi.com/anthropic")
         ("contextWindow" . 204800)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text"))
        (("id" . "MiniMax-M2.7-highspeed")
         ("name" . "MiniMax-M2.7-highspeed")
         ,%thinking-map
         ("baseUrl" . "https://api.minimaxi.com/anthropic")
         ("contextWindow" . 204800)
         ("maxTokens" . 131072)
         ("reasoning" . #t)
         ("input" "text")))
    ) ;define

  ) ;begin
) ;define-library
