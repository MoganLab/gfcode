;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;; worker 的扩展命令执行：解析注册表中的命令、执行只读会话、
;; 处理 fallback 降级重试，并把 notice/error/report 事件回投给 app。
;; 独立成模块以避免 worker.scm 超出 max-file-lines / max-tree-depth 限制。
(define-library (gfcode app interactive worker-extension-command)
  (export pi-tui-run-extension-command!
    pi-worker-run-extension-command-job!
    make-worker-model-restorer
  ) ;export
  (import (scheme base)
    (scheme write)
    (liii list)
    (liii path)
    (liii string)
    (liii pi ai config runtime)
    (liii pi ai message)
    (liii pi ai abort)
    (liii pi code cli args query)
    (liii pi code config)
    (liii pi code config request-model)
    (liii go)
    (liii pi code core extensions)
    (liii pi code core session-manager)
    (liii pi code modes flow)
    (gfcode app interactive worker-emit)
    (gfcode app interactive worker-model)
    (liii pi code core extension-result)
  ) ;import
  (begin

    (define (%aio-config cfg model-id)
      (pi-cfg-merge cfg
        (list '(provider . "all-in-one")
          '(provider-api . "all-in-one")
          (cons 'model-id model-id)
          '(model-meta . #f)
          '(supports-thinking . #t)
          '(api-key . #f)
          '(headers)
          '(proxy-url . #f)
        ) ;list
      ) ;pi-cfg-merge
    ) ;define
    (define (%drain-and-restorer-channel req-sel-chan provider model-id tl)
      (let ((dropped-select? #f))
        (let ((sent?
                (catch #t
                  (lambda ()
                    (let drain
                      ()
                      (let ((item (chan-try-recv! req-sel-chan #f)))
                        (when (pair? item)
                          (when (memq 'model_select item)
                            (set! dropped-select? #t)
                          ) ;when
                          (drain)
                        ) ;when
                      ) ;let
                    ) ;let
                    (chan-send! req-sel-chan (list provider model-id tl #f) 1000)
                  ) ;lambda
                  (lambda args #f)
                ) ;catch
              ) ;sent?
             ) ;
          (cons (and sent? #t) dropped-select?)
        ) ;let
      ) ;let
    ) ;define
    (define (make-worker-model-restorer eff-box req-sel-chan parsed event-chan base-cfg)
      (lambda (provider model-id)
        (when eff-box
          (let* ((base (pi-effective-cfg-ref eff-box))
                 (next (if (equal? provider "all-in-one")
                         (%aio-config base model-id)
                         (pi-derive-request-model base provider model-id parsed)
                       ) ;if
                 ) ;next
                ) ;
            (pi-effective-cfg-set! eff-box next)
          ) ;let*
        ) ;when
        (let ((result (if req-sel-chan
                        (%drain-and-restorer-channel req-sel-chan
                          provider
                          model-id
                          (pi-cfg-ref base-cfg 'thinking-level)
                        ) ;%drain-and-restorer-channel
                        (cons #t #f)
                      ) ;if
              ) ;result
             ) ;
          (if (car result)
            (begin
              (pi-tui-send-event! event-chan (list 'model_restored provider model-id))
              (when (cdr result)
                (pi-tui-send-event! event-chan
                  (list 'extension_command_notice
                    (string-append "Review ended before the model switch took effect; restored "
                      provider "/" model-id "."
                    ) ;string-append
                  ) ;list
                ) ;pi-tui-send-event!
              ) ;when
            ) ;begin
            (pi-tui-send-event! event-chan (list 'model_restore_failed provider model-id))
          ) ;if
        ) ;let
      ) ;lambda
    ) ;define

    (define* (pi-tui-run-extension-command! command
               args
               parsed
               cfg
               sfile
               event-chan
               (eff-box #f)
               (req-sel-chan #f)
               (entry-model #f)
             ) ;pi-tui-run-extension-command!
      (catch #t
        (lambda ()
          (let* ((handler (extension-command-def-handler command))
                 (restorer (make-worker-model-restorer eff-box req-sel-chan parsed event-chan cfg)
                 ) ;restorer
                 (ctx
                   (list (cons 'config cfg)
                     (cons 'extension-context (pi-cfg-ref cfg 'extension-context))
                     (cons 'model-restorer restorer)
                     (cons 'entry-model (and (pair? entry-model) entry-model))
                     (cons 'cwd (path->string (path-cwd)))
                     (cons 'no-session (pi-args-ref parsed 'no-session #f))
                     (cons 'timeout (pi-args-ref parsed 'timeout #f))
                     (cons 'session-timeout (pi-args-ref parsed 'session-timeout #f))
                     (cons 'max-turns (pi-args-ref parsed 'max-turns #f))
                     (cons 'run-isolated (lambda (thunk) (thunk)))
                     (cons 'fallback-runner
                       (lambda (prompt on-finish) (make-review-retry prompt on-finish))
                     ) ;cons
                   ) ;list
                 ) ;ctx
                 (result (handler args ctx))
                ) ;
            (cond ((eq? result #t) #t)
                  ((review-error? result)
                   (pi-tui-send-event! event-chan
                     (list 'extension_command_error (review-error-message result))
                   ) ;pi-tui-send-event!
                  ) ;
                  ((review-no-files? result) (%run-manual-notice result event-chan))
                  ((review-session-request? result)
                   (%run-review-session-loop result handler args ctx sfile event-chan)
                  ) ;
                  ((review-auto-request? result)
                   (%run-auto-with-rerun result handler args ctx cfg sfile event-chan)
                  ) ;
                  (else
                    (pi-tui-send-event! event-chan
                      (list 'extension_command_error
                        (string-append "Command returned no session request: "
                          (extension-command-def-name command)
                        ) ;string-append
                      ) ;list
                    ) ;pi-tui-send-event!
                  ) ;else
            ) ;cond
          ) ;let*
        ) ;lambda
        (lambda (tag . err)
          (unless (eq? tag 'extension-ui-cancelled)
            (pi-tui-send-event! event-chan
              (list 'extension_command_error
                (string-append (object->string tag) ": " (object->string err))
              ) ;list
            ) ;pi-tui-send-event!
          ) ;unless
        ) ;lambda
      ) ;catch
      (when
        (or (pi-aborted?)
          (not ((pi-cfg-ref cfg 'extension-trigger-pending? (lambda () #f))))
        ) ;or
        (pi-tui-send-event! event-chan (list 'agent_settled (pi-aborted?)))
      ) ;when
    ) ;define*

    (define (%run-manual-notice next event-chan)
      (cond
       ((review-error? next)
        (pi-tui-send-event! event-chan
          (list 'extension_command_error (review-error-message next))
        ) ;pi-tui-send-event!
       ) ;
       ((review-no-files? next)
        (pi-tui-send-event! event-chan
          (list 'extension_command_notice
            (or (and (string? (review-no-files-message next)) (review-no-files-message next))
              (and (string? (review-no-files-notice next)) (review-no-files-notice next))
              "No changed files found to review."
            ) ;or
          ) ;list
        ) ;pi-tui-send-event!
       ) ;
       (else (pi-tui-send-event! event-chan
               (list 'extension_command_error "Review returned no session request.")
             ) ;pi-tui-send-event!
       ) ;else
      ) ;cond
    ) ;define

    (define (%run-auto-with-rerun result handler args ctx cfg sfile event-chan)
      (if (eq? (%run-auto-review result cfg sfile event-chan) 'rerun-review)
        (let* ((margs
                 (string-join
                   (filter (lambda (t) (not (string=? t "--auto"))) (string-tokenize args))
                   " "
                 ) ;string-join
               ) ;margs
               (next (handler margs ctx))
              ) ;
          (if (review-session-request? next)
            (%run-review-session-loop next handler margs ctx sfile event-chan)
            (%run-manual-notice next event-chan)
          ) ;if
        ) ;let*
        #f
      ) ;if
    ) ;define
    (define (%run-review-session-loop result handler args ctx sfile event-chan)
      (let ((outcome (%run-extension-session result ctx sfile event-chan)))
        (if (eq? outcome 'rerun-review)
          (let ((next (handler args ctx)))
            (cond ((review-session-request? next)
                   (%run-review-session-loop next handler args ctx sfile event-chan)
                  ) ;
                  (else (%run-manual-notice next event-chan))
            ) ;cond
          ) ;let
        ) ;if
      ) ;let
    ) ;define
    (define (%run-extension-session result ctx sfile event-chan)
      (let ((notice (review-session-request-notice result)))
        (when notice
          (pi-tui-send-event! event-chan (list 'tps_report notice))
        ) ;when
      ) ;let
      (let ((final
             ((%session-isolate result ctx)
              (lambda ()
                (let ((response (%run-one-session result
                                  (review-session-request-prompt result)
                                  (review-session-request-on-finish result)
                                  event-chan
                                ) ;%run-one-session
                      ) ;response
                     ) ;
                  (if (and (not (pi-aborted?)) (review-retry? response))
                    (begin
                      (pi-tui-send-event! event-chan
                        (list 'tps_report "Structured review failed; retrying with fallback prompt.")
                      ) ;pi-tui-send-event!
                      (%run-one-session result
                        (review-retry-prompt response)
                        (review-retry-on-finish response)
                        event-chan
                      ) ;%run-one-session
                    ) ;begin
                    response
                  ) ;if
                ) ;let
              ) ;lambda
             ) ;
            ) ;final
           ) ;
        (cond ((pi-aborted?) #f)
              ((review-error? final)
               (pi-tui-send-event! event-chan
                 (list 'extension_command_error (review-error-message final))
               ) ;pi-tui-send-event!
              ) ;
              ((review-ok? final)
               (and (eq? (%deliver-review! final ctx sfile event-chan) 'rerun-review)
                 'rerun-review
               ) ;and
              ) ;
        ) ;cond
      ) ;let
    ) ;define
    (define (%persist-review-report! cfg sfile messages)
      (let ((write (pi-cfg-ref cfg 'extension-write #f)))
        (if (procedure? write)
          (%persist-runtime! cfg messages)
          (persist-new-messages! sfile '() messages 0)
        ) ;if
      ) ;let
    ) ;define
    (define (%run-auto-review result cfg sfile event-chan)
      (define (%report-error text)
        (pi-tui-send-event! event-chan (list 'extension_command_error text))
      ) ;define
      (define (%report-notice text)
        (pi-tui-send-event! event-chan (list 'extension_command_notice text))
      ) ;define
      (define (emit-report kind payload)
        (cond
         ((eq? kind 'review)
          (if (string? payload)
            (begin
              (%persist-review-report! cfg
                sfile
                (list (pi-assistant-message (list (pi-text-block payload))))
              ) ;%persist-review-report!
              (pi-tui-send-event! event-chan (list 'extension_command_report payload))
            ) ;begin
            (%report-error (string-append "Auto review produced a non-string report: "
                             (object->string payload)
                           ) ;string-append
            ) ;%report-error
          ) ;if
         ) ;
         ((eq? kind 'error)
          (if (string? payload)
            (pi-tui-send-event! event-chan (list 'extension_command_error payload))
            (%report-error (string-append "Auto review reported a non-string error: "
                             (object->string payload)
                           ) ;string-append
            ) ;%report-error
          ) ;if
         ) ;
         ((eq? kind 'info)
          (if (string? payload)
            (%report-notice payload)
            (%report-error (string-append "Auto review produced a non-string info message: "
                             (object->string payload)
                           ) ;string-append
            ) ;%report-error
          ) ;if
         ) ;
         (else (%report-error (string-append "Auto review sent an unsupported report kind: "
                                (object->string kind)
                              ) ;string-append
               ) ;%report-error
         ) ;else
        ) ;cond
      ) ;define
      (let ((runner (review-auto-request-runner result))
            (emit (make-tui-emit event-chan #f #t #t))
           ) ;
        (if (procedure? runner)
          (let ((rc (runner sfile emit emit-report)))
            (if (eq? rc 'rerun-review) 'rerun-review #f)
          ) ;let
          (pi-tui-send-event! event-chan
            (list 'extension_command_error "Auto review runner is unavailable.")
          ) ;pi-tui-send-event!
        ) ;if
      ) ;let
    ) ;define
    (define (%deliver-review! result ctx sfile event-chan)
      (let ((cfg (cdr (or (assoc 'config ctx) '(#f . #f))))
            (present (review-ok-present result))
            (findings (review-ok-findings result))
            (report (review-ok-report result))
           ) ;
        (cond
          (present
            (let ((res (present (or findings report))))
              (if (eq? res 'rerun-review) 'rerun-review #f)
            ) ;let
          ) ;present
          (findings
            (pi-tui-send-event! event-chan
              (list 'extension_command_notice
                (string-append "Review preview unavailable. Findings: "
                  (number->string (length findings))
                ) ;string-append
              ) ;list
            ) ;pi-tui-send-event!
          ) ;findings
          ((string? report)
           (%persist-review-report! cfg
             sfile
             (list (pi-assistant-message (list (pi-text-block report))))
           ) ;%persist-review-report!
           (pi-tui-send-event! event-chan (list 'extension_command_report report))
          ) ;
        ) ;cond
      ) ;let
    ) ;define
    (define (%session-isolate result ctx)
      (or (review-session-request-run-isolated result)
        (and (assoc 'run-isolated ctx) (cdr (assoc 'run-isolated ctx)))
        (lambda (thunk) (thunk))
      ) ;or
    ) ;define
    (define (%run-one-session result prompt on-finish event-chan)
      (run-session-flow (pi-args-set (review-session-request-parsed result) 'no-session #t)
        (pi-cfg-set (review-session-request-config result) 'extension-context #f)
        prompt
        (make-tui-emit event-chan #f #t #t)
        (lambda (msgs) (and (not (pi-aborted?)) (on-finish msgs)))
        #f
        '()
        #f
      ) ;run-session-flow
    ) ;define
    (define (pi-worker-run-extension-command-job! job parsed cfg sfile-box
             event-chan ensure-session-file . opt-eff-req
            ) ;
      (let ((command
              (or (find-extension-command (default-extension-registry) (cadr job))
                (find-extension-command (default-extension-registry)
                  (string-append "/" (cadr job))
                ) ;find-extension-command
              ) ;or
            ) ;command
           ) ;
        (if command
          (let ((sfile (ensure-session-file)))
            (pi-tui-run-extension-command! command
              (caddr job)
              parsed
              cfg
              sfile
              event-chan
              (and (pair? opt-eff-req) (car opt-eff-req))
              (and (pair? opt-eff-req) (pair? (cdr opt-eff-req)) (cadr opt-eff-req))
              (and (>= (length job) 4) (list-ref job 3))
            ) ;pi-tui-run-extension-command!
          ) ;let
          (begin
            (pi-tui-send-event! event-chan
              (list 'extension_command_error
                (string-append "Unknown extension command: " (cadr job))
              ) ;list
            ) ;pi-tui-send-event!
            (pi-tui-send-event! event-chan '(agent_settled #f))
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
