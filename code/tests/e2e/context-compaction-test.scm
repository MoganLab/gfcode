;; run-session-flow
;; 用真实 JSONL 和可控请求验证溢出恢复与摘要的父链。
;;
;; 语法
;; ----
;; (run-session-flow parsed cfg prompt emit finish file)
;; 参数
;; ----
;; cfg 使用本地请求桩，file 为独立临时会话。
;; 返回值
;; ----
;; 只结算最后的响应。拒绝恢复或摘要失败时保留请求错误。
(import (scheme base)
  (liii path)
  (liii uuid)
  (liii check)
  (liii string)
  (liii list)
  (liii pi ai message)
  (liii pi ai config model-metadata)
  (liii pi code core extensions)
  (liii pi code core extensions runtime)
  (liii pi code modes flow)
  (liii pi code core session-manager)
  (liii pi code core session-projection)
  (liii pi code core compaction session)
  (liii pi code core compaction flow)
  (liii pi code core compaction prompt)
) ;import
(check-set-mode! 'report-failed)

(define (run-case api mode)
  (let* ((dir (path-join (path-temp-dir) (uuid4)))
         (file (path->string (path-join dir "test.jsonl")))
         (calls 0)
         (summaries 0)
         (events '())
         (stop #f)
         (finished-msgs '())
         (reason (if (eq? mode 'ordinary) "HTTP 429: quota" "input too large"))
        ) ;
    (define (assistant-text-count msgs text)
      (count
        (lambda (msg)
          (and (pi-assistant-message? msg)
            (pair? (pi-assistant-message-content msg))
            (equal? (pi-text-block-text (car (pi-assistant-message-content msg))) text)
          ) ;and
        ) ;lambda
        msgs
      ) ;count
    ) ;define
    (define (request p c msgs sp tools emit timeout)
      (cond
       ((equal? sp PI_SUMMARIZATION_SYSTEM_PROMPT)
        (set! summaries (+ summaries 1))
        (check tools => '())
        (unless (memq mode '(final-threshold final-threshold-failed
                              pre-threshold-failed))
          (check-false (string-contains? (pi-user-message-content (car msgs)) "pending-question")
          ) ;check-false
        ) ;unless
        (if (memq mode '(failed final-threshold-failed pre-threshold-failed))
          (pi-assistant-message '()
            :stop-reason   "error"
            :error-message "summary unavailable"
          ) ;pi-assistant-message
          (pi-assistant-message (list (pi-text-block "digest")))
        ) ;if
       ) ;
       (else (set! calls (+ calls 1))
         (when (and (= calls 1) (eq? mode 'partial))
           (emit '((type . "text_delta") (delta . "part")))
         ) ;when
         (cond
          ((and (= calls 1) (memq mode '(final-threshold final-threshold-failed)))
           (pi-assistant-message (list (pi-text-block "done"))
             :api         api
             :stop-reason "stop"
             :usage       '((totalTokens . 950))
           ) ;pi-assistant-message
          ) ;
          ((eq? mode 'pre-threshold-failed)
           (pi-assistant-message (list (pi-text-block "done"))
             :stop-reason "stop"
             :usage       '((totalTokens . 10))
           ) ;pi-assistant-message
          ) ;
          ((or (= calls 1) (eq? mode 'again))
           (pi-assistant-message '()
             :api           api
             :stop-reason   "error"
             :error-message reason
             :error-code
             (and (not (eq? mode 'ordinary)) "context_length_exceeded")
           ) ;pi-assistant-message
          ) ;
          (else
            (check-true (string-contains? (pi-user-message-content (car msgs)) "digest"))
            (check (pi-user-message-content (car (reverse msgs))) => "pending-question")
            (pi-assistant-message (list (pi-text-block "done")))
          ) ;else
         ) ;cond
       ) ;else
      ) ;cond
    ) ;define
    (dynamic-wind
      (lambda ()
        (path-mkdir dir :parents #t :exist-ok #t)
        (save-session-header! file "test" "2026-12-17T00:00:00.000Z" ".")
        (persist-new-messages! file
          '()
          (list (pi-user-message (make-string 600 #\a))
            (pi-assistant-message (list (pi-text-block "old reply")))
          ) ;list
        ) ;persist-new-messages!
        (when (memq mode '(final-threshold final-threshold-failed
                            pre-threshold-failed))
          (path-write-text (path-join dir "settings.json")
            "{\"compaction\":{\"enabled\":true,\"reserveTokens\":100,\"keepRecentTokens\":20}}"
          ) ;path-write-text
        ) ;when
      ) ;lambda
      (lambda ()
        (run-session-flow (list '(no-skills . #t) (cons 'no-auto-compact (eq? mode 'disabled)))
          (list '(tools)
            (cons 'registry (make-extension-registry))
            (cons 'request-fn request)
            (cons 'provider-api api)
            (cons 'config-dir dir)
            (cons 'model-meta
              (and (memq mode '(final-threshold final-threshold-failed
                                 pre-threshold-failed))
                (pi-model-metadata "test-model"
                  "test-model"
                  api
                  #f
                  (if (eq? mode 'pre-threshold-failed) 100 1000)
                  100
                ) ;pi-model-metadata
              ) ;and
            ) ;cons
          ) ;list
          "pending-question"
          (lambda (ev . args) (set! events (cons ev events)))
          (lambda (msgs)
            (set! finished-msgs msgs)
            (set! stop (pi-assistant-message-stop-reason (car (reverse msgs))))
          ) ;lambda
          file
        ) ;run-session-flow
        (let ((retry? (memq mode '(ok again partial)))
              (compacted? (memq mode '(ok again partial final-threshold)))
              (entries (pi-read-session-entries file))
             ) ;
          (check calls => (if retry? 2 1))
          (check summaries
            =>
            (if (eq? mode 'pre-threshold-failed)
              2
              (if (or retry? (memq mode '(failed final-threshold
                                           final-threshold-failed)))
                1
                0
              ) ;if
            ) ;if
          ) ;check
          (unless (memq mode '(final-threshold final-threshold-failed
                                pre-threshold-failed))
            (check stop => (if (memq mode '(ok partial)) "stop" "error"))
          ) ;unless
          (check (length entries) => (if compacted? 6 5))
          (when retry?
            (check-true (pair? (memq 'compaction events)))
            (check-true (pair? (memq 'compaction_start events)))
            (check-true (pair? (memq 'compaction_done events)))
            (let-values (((msgs state diag) (pi-build-session-projection entries)))
              (check-true (string-contains? (pi-user-message-content (car msgs)) "digest"))
              (check
                (count
                  (lambda (m)
                    (and (pi-user-message? m)
                      (equal? (pi-user-message-content m) "pending-question")
                    ) ;and
                  ) ;lambda
                  msgs
                ) ;count
                =>
                1
              ) ;check
            ) ;let-values
          ) ;when
          (when (eq? mode 'failed)
            (check-true (pair? (memq 'compaction_start events)))
            (check-true (pair? (memq 'compaction_error events)))
          ) ;when
          (when (eq? mode 'final-threshold)
            (check-true (pair? (memq 'compaction_start events)))
            (check-true (pair? (memq 'compaction_done events)))
            (check (assistant-text-count finished-msgs "done") => 1)
            (let-values (((projected _state _diag) (pi-build-session-projection entries)))
              (check (assistant-text-count projected "done") => 1)
            ) ;let-values
          ) ;when
          (when (eq? mode 'final-threshold-failed)
            (check stop => "stop")
            (check-true (pair? (memq 'compaction_start events)))
            (check-true (pair? (memq 'compaction_error events)))
            (check-false (memq 'compaction_done events))
            (check (assistant-text-count finished-msgs "done") => 1)
          ) ;when
          (when (eq? mode 'pre-threshold-failed)
            (check calls => 1)
            (check stop => "stop")
            (check-true (pair? (memq 'compaction_error events)))
            (check (assistant-text-count finished-msgs "done") => 1)
          ) ;when
        ) ;let
      ) ;lambda
      (lambda () (path-rmdir dir))
    ) ;dynamic-wind
  ) ;let*
) ;define

(define (run-overflow-tool-projection-case)
  (let* ((dir (path-join (path-temp-dir) (uuid4)))
         (file (path->string (path-join dir "test.jsonl")))
         (tool-result-text "LATEST_TOOL_RESULT")
         (tool-use
           (pi-assistant-message
             (list (pi-tool-call-block "call-1" "read" '((path . "x")) #f))
             :stop-reason "toolUse"
           ) ;pi-assistant-message
         ) ;tool-use
         (tool-result (pi-tool-result-message "call-1"
                        "read"
                        (list (pi-text-block tool-result-text))
                        #f
                      ) ;pi-tool-result-message
         ) ;tool-result
         (messages
           (list (pi-user-message (make-string 1200 #\a))
             (pi-assistant-message (list (pi-text-block "prior reply")))
           ) ;list
         ) ;messages
        ) ;
    (define (request provider config msgs system-prompt tools emit timeout)
      (check tools => '())
      (pi-assistant-message (list (pi-text-block "digest")))
    ) ;define
    (define (result-count msgs)
      (count
        (lambda (msg)
          (and (pi-tool-result-message? msg)
            (pair? (pi-tool-result-message-content msg))
            (equal? (pi-text-block-text (car (pi-tool-result-message-content msg)))
              tool-result-text
            ) ;equal?
          ) ;and
        ) ;lambda
        msgs
      ) ;count
    ) ;define
    (dynamic-wind (lambda ()
                    (path-mkdir dir :parents #t :exist-ok #t)
                    (path-write-text (path-join dir "settings.json")
                      "{\"compaction\":{\"enabled\":true,\"reserveTokens\":100,\"keepRecentTokens\":20}}"
                    ) ;path-write-text
                    (save-session-header! file "test" "2026-12-17T00:00:00.000Z" ".")
                    (persist-new-messages! file '() messages)
                  ) ;lambda
      (lambda ()
        (let*-values (((initial state diag)
                       (pi-build-session-projection (pi-read-session-entries file))
                      ) ;
                     ) ;
          (let* ((cfg
                   (bind-extension-runtime (list '(tools)
                                             (cons 'registry (make-extension-registry))
                                             (cons 'request-fn request)
                                             (cons 'provider-api "openai-responses")
                                             (cons 'config-dir dir)
                                             (cons 'model-meta
                                               (pi-model-metadata "test-model" "test-model" "openai-responses" #f 1000 100)
                                             ) ;cons
                                           ) ;list
                     file
                   ) ;bind-extension-runtime
                 ) ;cfg
                 (state (vector initial (length initial)))
                 (options (pi-make-compaction-option '() cfg file state 600))
                 (overflow-compactor (cdr (assoc 'overflow-compactor options)))
                 (projection (overflow-compactor (append initial (list tool-use tool-result))))
                 (entries (pi-read-session-entries file))
                ) ;
            (check (result-count projection) => 1)
            (let-values (((persisted _state _diag) (pi-build-session-projection entries)))
              (check (result-count persisted) => 1)
            ) ;let-values
          ) ;let*
        ) ;let*-values
      ) ;lambda
      (lambda () (path-rmdir dir))
    ) ;dynamic-wind
  ) ;let*
) ;define

(for-each (lambda (api) (run-case api 'ok))
  '("openai-responses" "openai-completions" "anthropic-messages"
    "google-generative-ai")
) ;for-each
(for-each (lambda (mode) (run-case "openai-responses" mode))
  '(ordinary disabled failed again partial final-threshold
     final-threshold-failed pre-threshold-failed)
) ;for-each
(run-overflow-tool-projection-case)

(define (run-default-window-case window usage-tokens settings-json compact?)
  (let* ((dir (path-join (path-temp-dir) (uuid4)))
         (file (path->string (path-join dir "test.jsonl")))
         (calls 0)
         (summaries 0)
         (events '())
        ) ;
    (define (request p c msgs sp tools emit timeout)
      (if (equal? sp PI_SUMMARIZATION_SYSTEM_PROMPT)
        (begin
          (set! summaries (+ summaries 1))
          (pi-assistant-message (list (pi-text-block "default-window-digest")))
        ) ;begin
        (begin
          (set! calls (+ calls 1))
          (pi-assistant-message (list (pi-text-block "ok"))
            :stop-reason "stop"
            :usage       '((totalTokens . 100))
          ) ;pi-assistant-message
        ) ;begin
      ) ;if
    ) ;define
    (dynamic-wind
      (lambda ()
        (path-mkdir dir :parents #t :exist-ok #t)
        (path-write-text (path-join dir "settings.json") settings-json)
        (save-session-header! file "test" "2026-12-17T00:00:00.000Z" ".")
        (persist-new-messages! file
          '()
          (list (pi-user-message (make-string 400 #\a))
            (pi-assistant-message (list (pi-text-block "old reply"))
              :stop-reason "stop"
              :usage       (list (cons 'totalTokens usage-tokens))
            ) ;pi-assistant-message
          ) ;list
        ) ;persist-new-messages!
      ) ;lambda
      (lambda ()
        (let ((finished #f))
          (run-session-flow '((no-skills . #t))
            (list '(tools)
              (cons 'registry (make-extension-registry))
              (cons 'request-fn request)
              (cons 'provider-api "openai-responses")
              (cons 'config-dir dir)
              (cons 'model-meta
                (pi-model-metadata "test-model" "test-model" "openai-responses" #f window 100)
              ) ;cons
            ) ;list
            "next"
            (lambda (ev . args) (set! events (cons ev events)))
            (lambda (msgs) (set! finished msgs))
            file
          ) ;run-session-flow
          (check calls => 1)
          (check summaries => (if compact? 1 0))
          (if compact?
            (begin
              (check-true (pair? (memq 'compaction_done events)))
              (check-true (string-contains? (pi-user-message-content (car finished))
                            "default-window-digest"
                          ) ;string-contains?
              ) ;check-true
            ) ;begin
            (check-false (memq 'compaction_start events))
          ) ;if
        ) ;let
      ) ;lambda
      (lambda () (path-rmdir dir))
    ) ;dynamic-wind
  ) ;let*
) ;define

(run-default-window-case 262144 131072 "{}" #f)
(run-default-window-case 272000 135998 "{}" #f)
(run-default-window-case 272000 136000 "{}" #t)
(run-default-window-case 272000 136000
  "{\"compaction\":{\"reserveTokens\":16384}}" #f
) ;run-default-window-case
(run-default-window-case 1000000 400000
  "{\"compaction\":{\"reserveTokens\":600000}}" #t
) ;run-default-window-case

(check-report)
