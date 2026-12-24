;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; worker 事件桥：安全发送助手 + 错误文本提取 + agent 会话事件到 TUI 卡片事件的翻译
(define-library (gfcode app interactive worker-emit)
  (export pi-tui-send-event! %assistant-error-text make-tui-emit)
  (import (scheme base) (liii go) (liii string) (liii pi code modes output))
  (begin

    (define (pi-tui-send-event! ch ev)
      (catch #t (lambda () (chan-send! ch ev 2000)) (lambda (t . a) #f))
    ) ;define

    (define (%assistant-error-text msg)
      (let* ((stop-reason (pi-message-field msg 'stopReason ""))
             (err-msg (pi-message-field msg 'errorMessage #f))
            ) ;
        (and (equal? stop-reason "error")
          (if
            (and (string? err-msg) (not (string-null? (string-trim-both err-msg))))
            err-msg
            "Error"
          ) ;if
        ) ;and
      ) ;let*
    ) ;define

    (define (%take-thinking-lines text)
      (let ((newline-at (string-index text #\newline)))
        (if (not newline-at)
          (cons text '())
          (let ((rest (%take-thinking-lines (substring text (+ newline-at 1) (string-length text)))
                ) ;rest
               ) ;
            (cons (car rest) (cons (substring text 0 newline-at) (cdr rest)))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%flush-thinking-lines! event-chan lines)
      (for-each (lambda (line)
                  (pi-tui-send-event! event-chan (list 'assistant_thinking_line line))
                ) ;lambda
        lines
      ) ;for-each
    ) ;define

    (define (%thinking-delta event-chan buffer ev)
      (let ((delta-entry (assoc 'delta ev)))
        (if (and delta-entry (string? (cdr delta-entry)))
          (let* ((split (%take-thinking-lines (string-append buffer (cdr delta-entry))))
                 (lines (cdr split))
                ) ;
            (%flush-thinking-lines! event-chan lines)
            (car split)
          ) ;let*
          buffer
        ) ;if
      ) ;let
    ) ;define

    (define (%thinking-end event-chan buffer)
      (unless (string-null? (string-trim-both buffer))
        (%flush-thinking-lines! event-chan (list buffer))
      ) ;unless
      (pi-tui-send-event! event-chan '(assistant_thinking_end))
      ""
    ) ;define

    (define (%text-delta event-chan text-streamed? ev)
      (let ((delta-entry (assoc 'delta ev)))
        (if
          (and delta-entry
            (string? (cdr delta-entry))
            (not (string-null? (cdr delta-entry)))
          ) ;and
          (let ((delta (cdr delta-entry)))
            (pi-tui-send-event! event-chan (list 'assistant_text_delta delta))
            (or text-streamed? (not (string-null? (string-trim-both delta))))
          ) ;let
          text-streamed?
        ) ;if
      ) ;let
    ) ;define

    (define (%text-end event-chan text-streamed?)
      (when text-streamed?
        (pi-tui-send-event! event-chan '(assistant_text_end))
      ) ;when
      text-streamed?
    ) ;define

    (define (%message-update event-chan buffer text-streamed? ev)
      (let* ((type-entry (assoc 'type ev)) (stream-type (and type-entry (cdr type-entry))))
        (cond ((equal? stream-type "thinking_delta")
               (cons (%thinking-delta event-chan buffer ev) text-streamed?)
              ) ;
              ((equal? stream-type "thinking_end")
               (cons (%thinking-end event-chan buffer) text-streamed?)
              ) ;
              ((equal? stream-type "text_delta")
               (cons buffer (%text-delta event-chan text-streamed? ev))
              ) ;
              ((equal? stream-type "text_end")
               (cons buffer (%text-end event-chan text-streamed?))
              ) ;
              (else (cons buffer text-streamed?))
        ) ;cond
      ) ;let*
    ) ;define

    (define* (make-tui-emit event-chan
               (window-arg #f)
               (defer-settlement? #f)
               (extension-error? #f)
             ) ;make-tui-emit
      (let ((aborted? #f)
            (call-args-map '())
            (thinking-line-buffer "")
            (text-streamed? #f)
            (active-node-window #f)
           ) ;
        (define (current-window)
          (or active-node-window (if (procedure? window-arg) (window-arg) window-arg))
        ) ;define
        (lambda (event-type . args)
          (cond
           ((eq? event-type 'message_update)
            (when (>= (length args) 2)
              (let ((res (%message-update event-chan thinking-line-buffer text-streamed? (cadr args))
                    ) ;res
                   ) ;
                (set! thinking-line-buffer (car res))
                (set! text-streamed? (cdr res))
              ) ;let
            ) ;when
           ) ;
           ((eq? event-type 'tool_execution_start)
            (when (>= (length args) 3)
              (let ((id (car args)) (name (cadr args)) (call-args (caddr args)))
                (set! call-args-map (cons (cons id call-args) call-args-map))
                (pi-tui-send-event! event-chan (list 'tool_execution_start id name call-args))
              ) ;let
            ) ;when
           ) ;
           ((eq? event-type 'tool_execution_update)
            (when (>= (length args) 4)
              (pi-tui-send-event! event-chan
                (list 'tool_execution_update (car args) (cadr args) (caddr args) (cadddr args))
              ) ;pi-tui-send-event!
            ) ;when
           ) ;
           ((eq? event-type 'tool_execution_end)
            (let* ((id (if (pair? args) (car args) ""))
                   (name (if (> (length args) 1) (cadr args) "tool"))
                   (raw-res (if (> (length args) 2) (caddr args) ""))
                   (is-err? (if (> (length args) 3) (cadddr args) #f))
                   (call-args
                     (let ((entry (assoc id call-args-map)))
                       (if entry (cdr entry) '())
                     ) ;let
                   ) ;call-args
                   (duration-ms (and (> (length args) 4) (list-ref args 4)))
                  ) ;
              (pi-tui-send-event! event-chan
                (list 'tool_execution_end id name call-args is-err? raw-res duration-ms)
              ) ;pi-tui-send-event!
            ) ;let*
           ) ;
           ((eq? event-type 'message_end)
            (when (pair? args)
              (let* ((msg (car args))
                     (role (pi-message-field msg 'role ""))
                     (content (pi-message-field msg 'content '()))
                     (text (pi-content-text content))
                     (err-text (%assistant-error-text msg))
                     (usage (pi-message-field msg 'usage '()))
                    ) ;
                (when (and (equal? role "assistant") (pair? usage))
                  (pi-tui-send-event! event-chan (list 'message_usage usage (current-window)))
                ) ;when
                (let ((was-streamed? (and (equal? role "assistant") text-streamed?)))
                  (when was-streamed?
                    (pi-tui-send-event! event-chan '(assistant_text_end))
                    (set! text-streamed? #f)
                  ) ;when
                  (when
                    (and (equal? role "assistant")
                      (not was-streamed?)
                      (not (string-null? (string-trim-both text)))
                    ) ;and
                    (pi-tui-send-event! event-chan (list 'assistant_text text))
                  ) ;when
                ) ;let
                (when (and (equal? role "assistant") err-text)
                  (pi-tui-send-event! event-chan
                    (if extension-error?
                      (list 'extension_command_error err-text)
                      (list 'error err-text)
                    ) ;if
                  ) ;pi-tui-send-event!
                ) ;when
              ) ;let*
            ) ;when
           ) ;
           ((eq? event-type 'compaction)
            (pi-tui-send-event! event-chan (list 'compaction))
           ) ;
           ((eq? event-type 'compaction_start)
            (when (pair? args)
              (pi-tui-send-event! event-chan (list 'tps_report (car args)))
            ) ;when
           ) ;
           ((eq? event-type 'compaction_done)
            (when (pair? args)
              (pi-tui-send-event! event-chan (list 'tps_report (car args)))
            ) ;when
           ) ;
           ((eq? event-type 'compaction_error)
            (when (pair? args)
              (pi-tui-send-event! event-chan
                (list 'tps_report (string-append "Automatic compaction failed: " (car args)))
              ) ;pi-tui-send-event!
            ) ;when
           ) ;
           ((eq? event-type 'active_node)
            (when (pair? args)
              (let ((node (car args)))
                (when (pair? node)
                  (when (and (>= (length node) 4) (number? (list-ref node 3)))
                    (set! active-node-window (list-ref node 3))
                  ) ;when
                  (pi-tui-send-event! event-chan (list 'active_node node))
                ) ;when
              ) ;let
            ) ;when
           ) ;
           ((eq? event-type 'retry)
            (when (pair? args)
              (pi-tui-send-event! event-chan (list 'retry (car args)))
            ) ;when
           ) ;
           ((memq event-type '(recovery_wait recovery_tick recovery_retry
                                recovery_end))
            (pi-tui-send-event! event-chan (cons event-type args))
           ) ;
           ((eq? event-type 'thinking_clamp)
            (when (pair? args)
              (pi-tui-send-event! event-chan (list 'thinking_clamp (car args)))
            ) ;when
           ) ;
           ((eq? event-type 'agent_settled)
            (set! text-streamed? #f)
            (set! active-node-window #f)
            (set! aborted? (and (pair? args) (car args)))
            (unless defer-settlement?
              (pi-tui-send-event! event-chan (list 'agent_settled aborted?))
            ) ;unless
           ) ;
           ((eq? event-type 'worker_job_finished)
            (pi-tui-send-event! event-chan (list 'agent_settled aborted?))
           ) ;
           (else #t)
          ) ;cond
        ) ;lambda
      ) ;let
    ) ;define*

  ) ;begin
) ;define-library
