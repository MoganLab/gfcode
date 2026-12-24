;;
;; Ported from @earendil-works/pi-coding-agent (https://github.com/earendil-works/pi)
;; Original work Copyright (c) 2025 Mario Ortiz Manero / Earendil Works
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 会话条目到 LLM 上下文消息的单一映射（投影基础）：
;; 抽取自压缩层的 %as-pi-message，固化为纯函数，供投影层独立使用
(define-library (liii pi code core session-manager messages)
  (import (scheme base)
    (liii pi ai message)
    (liii pi code core session-entry)
    (liii pi code core session-manager normalize)
  ) ;import
  (export pi-entry-to-context-messages)
  (begin

    (define (%entry-ref obj key)
      (let* ((str-key (if (symbol? key) (symbol->string key) key))
             (sym-key (if (string? key) (string->symbol key) key))
             (pair (or (assoc str-key obj) (assoc sym-key obj)))
            ) ;
        (if pair (cdr pair) #f)
      ) ;let*
    ) ;define

    (define (%json-true? v)
      (or (eq? #t v) (eq? v 'true))
    ) ;define

    (define (%lax-content role content)
      (cond
       ((and (equal? role "user")
          (or (not content) (eq? content 'null) (null? content))
        ) ;and
        ""
       ) ;
       ((or (not content) (eq? content 'null) (null? content)) '())
       (else content)
      ) ;cond
    ) ;define

    (define (%to-list-content c)
      (cond ((vector? c) (vector->list c))
            (else c)
      ) ;cond
    ) ;define

    (define (%extension-context se)
      (if (equal? (pi-session-entry-type se) "custom_message")
        (let* ((fields (pi-session-state-entry-fields se))
               (content (%lax-content "user" (%to-list-content (%entry-ref fields "content"))))
              ) ;
          (list (json->pi-message (list (cons "role" "user") (cons "content" content))))
        ) ;let*
        '()
      ) ;if
    ) ;define

    (define (pi-entry-to-context-messages entry)
      (let ((se (json->pi-session-entry entry)))
        (if (not (pi-session-message-entry? se))
          (%extension-context se)
          (let* ((raw-msg (pi-session-message-entry-message se))
                 (msg (if (pi-message? raw-msg) raw-msg (pi-normalize-session-msg raw-msg)))
                ) ;
            (cond
             ((pi-user-message? msg)
              (list
                (pi-user-message (%lax-content "user" (%to-list-content (pi-user-message-content msg)))
                ) ;pi-user-message
              ) ;list
             ) ;
             ((pi-assistant-message? msg)
              (list
                (pi-assistant-message (%lax-content "assistant" (%to-list-content (pi-assistant-message-content msg)))
                  :stop-reason   (pi-assistant-message-stop-reason msg)
                  :error-message (pi-assistant-message-error-message msg)
                  :error-code    (pi-assistant-message-error-code msg)
                  :usage         (pi-assistant-message-usage msg)
                  :provider      (pi-assistant-message-provider msg)
                  :model         (pi-assistant-message-model msg)
                  :api           (pi-assistant-message-api msg)
                ) ;pi-assistant-message
              ) ;list
             ) ;
             ((pi-tool-result-message? msg)
              (list
                (pi-tool-result-message (pi-tool-result-message-tool-call-id msg)
                  (pi-tool-result-message-tool-name msg)
                  (%lax-content "toolResult"
                    (%to-list-content (pi-tool-result-message-content msg))
                  ) ;%lax-content
                  (pi-tool-result-message-is-error msg)
                  :timestamp (pi-tool-result-message-timestamp msg)
                  :details   (pi-tool-result-message-details msg)
                ) ;pi-tool-result-message
              ) ;list
             ) ;
             ((and (pair? msg) (equal? (%entry-ref msg "role") "user"))
              (list
                (pi-user-message (%lax-content "user" (%to-list-content (%entry-ref msg "content")))
                ) ;pi-user-message
              ) ;list
             ) ;
             ((and (pair? msg) (equal? (%entry-ref msg "role") "assistant"))
              (list
                (pi-assistant-message (%lax-content "assistant" (%to-list-content (%entry-ref msg "content")))
                  :stop-reason   (or (%entry-ref msg "stopReason") "stop")
                  :error-message (%entry-ref msg "errorMessage")
                  :usage         (%entry-ref msg "usage")
                  :provider      (%entry-ref msg "provider")
                  :model         (%entry-ref msg "model")
                  :api           (%entry-ref msg "api")
                ) ;pi-assistant-message
              ) ;list
             ) ;
             ((and (pair? msg) (equal? (%entry-ref msg "role") "toolResult"))
              (list
                (pi-tool-result-message (or (%entry-ref msg "toolCallId") "")
                  (or (%entry-ref msg "toolName") "")
                  (%lax-content "toolResult" (%to-list-content (%entry-ref msg "content")))
                  (%json-true? (%entry-ref msg "isError"))
                  :details (%entry-ref msg "details")
                ) ;pi-tool-result-message
              ) ;list
             ) ;
             ((and (pair? msg) (equal? (%entry-ref msg "role") "bashExecution"))
              (if (%json-true? (%entry-ref msg "excludeFromContext"))
                '()
                (list (pi-user-message (pi-bash-execution->user-text (%entry-ref msg "command")
                                         (%entry-ref msg "output")
                                         (%entry-ref msg "exitCode")
                                       ) ;pi-bash-execution->user-text
                      ) ;pi-user-message
                ) ;list
              ) ;if
             ) ;
             (else '())
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
