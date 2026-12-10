;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core session-stats stats)
  (import (scheme base) (liii base) (liii pi code core session-stats token-stats))
  (export make-pi-session-stats pi-session-stats? pi-session-stats-session-file
    pi-session-stats-session-id pi-session-stats-session-id-set!
    pi-session-stats-session-name pi-session-stats-session-name-set!
    pi-session-stats-total-messages pi-session-stats-total-messages-set!
    pi-session-stats-user-messages pi-session-stats-user-messages-set!
    pi-session-stats-assistant-messages pi-session-stats-assistant-messages-set!
    pi-session-stats-tool-calls pi-session-stats-tool-calls-set!
    pi-session-stats-tool-results pi-session-stats-tool-results-set!
    pi-session-stats-tokens pi-session-stats-cost pi-session-stats-cost-set!
    pi-session-stats-models pi-session-stats-models-set!
    pi-session-stats-duration-seconds pi-session-stats-duration-seconds-set!
  ) ;export
  (begin

    (define*-record-type <pi-session-stats>
      (make-pi-session-stats session-file
        (session-id #f)
        (session-name #f)
        (total-messages 0)
        (user-messages 0)
        (assistant-messages 0)
        (tool-calls 0)
        (tool-results 0)
        (tokens (make-pi-session-token-stats))
        (cost 0)
        ;; 退出/统计用：本轮 assistant 消息中出现过的模型 id 去重列表（出现序）
        (models '())
        ;; 会话时长（秒）：头部 timestamp 到最后一条消息 timestamp 的间隔
        ;; 无消息或时间戳解析失败时为 #f
        (duration-seconds #f)
      ) ;make-pi-session-stats
      pi-session-stats?
      (session-file pi-session-stats-session-file)
      (session-id pi-session-stats-session-id pi-session-stats-session-id-set!)
      (session-name pi-session-stats-session-name pi-session-stats-session-name-set!)
      (total-messages pi-session-stats-total-messages
        pi-session-stats-total-messages-set!
      ) ;total-messages
      (user-messages pi-session-stats-user-messages
        pi-session-stats-user-messages-set!
      ) ;user-messages
      (assistant-messages pi-session-stats-assistant-messages
        pi-session-stats-assistant-messages-set!
      ) ;assistant-messages
      (tool-calls pi-session-stats-tool-calls pi-session-stats-tool-calls-set!)
      (tool-results pi-session-stats-tool-results pi-session-stats-tool-results-set!)
      (tokens pi-session-stats-tokens)
      (cost pi-session-stats-cost pi-session-stats-cost-set!)
      (models pi-session-stats-models pi-session-stats-models-set!)
      (duration-seconds pi-session-stats-duration-seconds
        pi-session-stats-duration-seconds-set!
      ) ;duration-seconds
    ) ;define*-record-type

  ) ;begin
) ;define-library
