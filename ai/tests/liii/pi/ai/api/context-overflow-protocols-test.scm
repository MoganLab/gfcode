;; context-overflow-protocols
;; Streaming protocol adapters preserve structured context-overflow errors.
;;
;; 语法
;; ----
;; The test starts a local HTTP server and calls the four streaming adapters.
;;
;; 参数
;; ----
;; No parameters. The server returns deterministic protocol-specific HTTP 400 bodies.
;;
;; 返回值
;; ----
;; Overflow responses carry context_length_exceeded and the parsed provider message.
;; Similar non-overflow errors keep no context error code.

(import (scheme base)
  (liii check)
  (liii string)
  (liii path)
  (liii subprocess)
  (liii pi ai message)
  (liii pi ai api anthropic-messages)
  (liii pi ai api openai-completions)
  (liii pi ai api openai-responses stream)
  (liii pi ai api google-generative-ai stream)
) ;import

(check-set-mode! 'report-failed)

(define (parse-port-line line)
  (if (and (string? line) (string-starts? line "PORT:"))
    (string->number (string-trim (substring line 5 (string-length line))))
    #f
  ) ;if
) ;define

(define (make-config provider model-id base-url)
  `((provider . ,provider)
    (model-id . ,model-id)
    (api-key . "test-key")
    (model-meta (base-url . ,base-url) (max-tokens . 1024))
    (proxy-url . #f)
    (tools)
    (settings (retry (enabled . #f))))
) ;define

(define (request-anthropic base-url text)
  (anthropic-request-stream (make-config "anthropic" "claude-test" base-url)
    (list (pi-user-message text))
    #f
    '()
    #f
    10
  ) ;anthropic-request-stream
) ;define

(define (request-openai base-url text)
  (openai-request-stream (make-config "openai" "gpt-test" base-url)
    (list (pi-user-message text))
    #f
    '()
    #f
    10
  ) ;openai-request-stream
) ;define

(define (request-responses base-url text)
  (responses-request-stream (make-config "openai" "gpt-test" base-url)
    (list (pi-user-message text))
    #f
    '()
    #f
    10
  ) ;responses-request-stream
) ;define

(define (request-gemini base-url text)
  (gemini-request-stream (make-config "google" "gemini-test" base-url)
    (list (pi-user-message text))
    #f
    '()
    #f
    10
  ) ;gemini-request-stream
) ;define

(define (check-overflow response expected-message)
  (check (pi-assistant-message-stop-reason response) => "error")
  (check (pi-assistant-message-error-code response) => "context_length_exceeded")
  (let ((message (pi-assistant-message-error-message response)))
    (check-true (string-starts? message "HTTP 400: "))
    (check-true (string-contains? message expected-message))
    (check (string-contains? message "HTTP 400: HTTP 400:") => #f)
    (check (string-contains? message "{\"error\"") => #f)
  ) ;let
) ;define

(define (check-not-overflow response)
  (check (pi-assistant-message-stop-reason response) => "error")
  (check-false (pi-assistant-message-error-code response))
) ;define

(define (check-openai-usage base-url)
  (let* ((response (request-openai base-url "usage-success"))
         (usage (pi-assistant-message-usage response))
        ) ;
    (check (pi-assistant-message-stop-reason response) => "stop")
    (check (cdr (assoc 'input usage)) => 40)
    (check (cdr (assoc 'output usage)) => 45)
    (check (cdr (assoc 'cacheRead usage)) => 80)
    (check (cdr (assoc 'cacheWrite usage)) => 0)
    (check (cdr (assoc 'totalTokens usage)) => 165)
  ) ;let*
) ;define

(let* ((stub-file (if (file-exists? "tests/stub_context_overflow_server.py")
                    "tests/stub_context_overflow_server.py"
                    "ai/tests/stub_context_overflow_server.py"
                  ) ;if
       ) ;stub-file
       (server (process-spawn (list "python3" stub-file) :stdout 'pipe))
       (port (parse-port-line (process-read-line server)))
      ) ;
  (check-true (number? port))
  (let ((url (string-append "http://127.0.0.1:" (number->string port))))
    (check-overflow (request-anthropic url "context-overflow") "prompt is too long")
    (check-not-overflow (request-anthropic url "false-positive"))
    (check-overflow (request-openai url "context-overflow")
      "maximum context length"
    ) ;check-overflow
    (check-not-overflow (request-openai url "false-positive"))
    (check-overflow (request-responses url "context-overflow")
      "maximum context length"
    ) ;check-overflow
    (check-not-overflow (request-responses url "false-positive"))
    (check-overflow (request-gemini url "context-overflow")
      "exceeds the maximum number"
    ) ;check-overflow
    (check-not-overflow (request-gemini url "false-positive"))
    (check-openai-usage url)
  ) ;let
  (process-kill server)
  (process-wait server 1000)
  (process-close server)
) ;let*

(check-report)
