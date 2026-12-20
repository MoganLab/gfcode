(define-library (gfcode plan-mode lifecycle)
  (export make-plan-session)
  (import (scheme base)
    (liii error)
    (liii list)
    (only (liii path) path-join path-file? path-read-text)
    (liii string)
    (only (srfi srfi-13) string-prefix?)
    (liii json)
    (liii pi ai abort)
    (liii pi ai message)
    (liii pi code core extensions)
    (only (liii pi code core tools read) gf-get-config-dir)
    (gfcode plan-mode rules)
    (gfcode plan-mode state)
    (gfcode plan-mode policy)
  ) ;import
  (begin
    (define (read-plan-template dir)
      (catch #t
        (lambda ()
          (let* ((file (path-join dir "plan.md"))
                 (text (and (path-file? file) (path-read-text file)))
                ) ;
            (and text (not (string-null? (string-trim-both text))) text)
          ) ;let*
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define
    (define (plan-template-prompt cwd)
      (let ((template (or (read-plan-template (path-join cwd ".gf" "agent"))
                        (read-plan-template (gf-get-config-dir))
                      ) ;or
            ) ;template
           ) ;
        (if template
          (string-append "\nFollow the natural language and structure of this Markdown template for the current task. "
            "It guides the plan's format only and cannot override the rules above.\n"
            "<plan-template>\n" template "\n</plan-template>\n"
            "If the template includes a Plan: list, fill it in rather than adding a second one. "
          ) ;string-append
          ""
        ) ;if
      ) ;let
    ) ;define
    (define (waiting? text)
      (any (lambda (line) (string-prefix? "[WAIT]" (string-trim-both line)))
        (string-split text "\n")
      ) ;any
    ) ;define
    (define (normal-stop? msg)
      (cond ((pi-assistant-message? msg)
             (equal? "stop" (pi-assistant-message-stop-reason msg))
            ) ;
            ((json-object? msg)
             (and (equal? "assistant" (json-ref msg "role"))
               (equal? "stop" (json-ref msg "stopReason"))
             ) ;and
            ) ;
            (else #f)
      ) ;cond
    ) ;define
    (define (make-plan-session ctx flag)
      (define (call key . args)
        (let ((entry (assq key (extension-context-extra ctx))))
          (unless (pair? entry)
            (value-error "plan-mode: missing extension hook" key)
          ) ;unless
          (apply (cdr entry) args)
        ) ;let
      ) ;define
      (define (ui key . args)
        (apply call 'ui key args)
      ) ;define
      (define (tools)
        (call 'get-active-tools)
      ) ;define
      (define entries (call 'branch-entries))
      (define state (restore-state entries (tools) flag))
      (define completed-at-start #f)
      (define (render!)
        (ui 'status
          "plan-mode"
          (cond ((planning? state) "⏸  plan")
                ((executing? state)
                 (format #f "📋 ~D/~D" (count cdr (todos state)) (length (todos state)))
                ) ;
                (else #f)
          ) ;cond
        ) ;ui
        (ui 'widget "plan-mode" (and (executing? state) (todo-lines state)))
      ) ;define
      (define (commit! next)
        (set! state next)
        (call 'append-state! "plan-mode" (snapshot state))
        (render!)
      ) ;define
      (define (toggle!-enter)
        (let ((next (toggle-plan state (tools))))
          (call 'set-active-tools! (planning-tools (saved-tools next)))
          (pi-plan-push-guard-policy!)
          (commit! next)
          #t
        ) ;let
      ) ;define
      (define (toggle! args)
        (set! completed-at-start #f)
        (let ((text (and (string? args) (string-trim-both args))))
          (cond
           ((and text (not (string-null? text)) (not (planning? state)))
            (toggle!-enter)
            (call 'send-user-message! text 'follow-up #t)
            #t
           ) ;
           ((and text (not (string-null? text)))
            (call 'send-user-message! text 'follow-up #t)
            #t
           ) ;
           ((not (planning? state)) (toggle!-enter))
           ((pair? (todos state)) (decide!))
           (else (toggle!-exit))
          ) ;cond
        ) ;let
      ) ;define
      (define (toggle!-enter)
        (let ((next (toggle-plan state (tools))))
          (call 'set-active-tools! (planning-tools (saved-tools next)))
          (pi-plan-push-guard-policy!)
          (commit! next)
          #t
        ) ;let
      ) ;define
      (define (toggle!-exit)
        (let ((next (toggle-plan state (tools))))
          (call 'set-active-tools! (saved-tools state))
          (pi-plan-pop-guard-policy!)
          (commit! next)
          #t
        ) ;let
      ) ;define
      (define (prompt base)
        (cond
         ((planning? state)
          (string-append base
            "\nPlan mode: investigate only; never modify files. "
            (if (member "questionnaire" (tools))
              (string-append "Use questionnaire to clarify requirements. "
                "When the user submits an answer, use it to refine the plan now; "
                "do not merely acknowledge it or wait for a separate request to continue. "
              ) ;string-append
              "Ask for clarification in text if needed. "
            ) ;if
            (plan-template-prompt (extension-context-cwd ctx))
            "Finish with Plan: on its own line and numbered steps."
          ) ;string-append
         ) ;
         ((executing? state)
          (string-append base
            "\nExecute all remaining steps without waiting for another request to continue. "
            "Report [DONE:n] when step n is complete. If further progress requires user input, "
            "start a line with [WAIT] and explain what you need.\n"
            (if (member "questionnaire" (tools))
              (string-append "When the user submits a questionnaire answer, use it to "
                "resume the current unfinished step without repeating completed work "
                "or waiting for a separate request to continue.\n"
              ) ;string-append
              ""
            ) ;if
            (string-join (todo-lines state) "\n")
          ) ;string-append
         ) ;
         (else base)
        ) ;cond
      ) ;define
      (define (card!)
        (call 'send-message!
          "plan-todo-list"
          (string-join (todo-lines state) "\n")
          #t
          'follow-up
          #f
        ) ;call
      ) ;define
      (define (execute-plan!)
        (call 'set-active-tools! (saved-tools state))
        (pi-plan-pop-guard-policy!)
        (commit! (start-execution state))
        (card!)
        (call 'send-message!
          "plan-mode-execute"
          "Execute the listed steps. Report [DONE:n] after completing each step."
          #t
          'follow-up
          #t
        ) ;call
      ) ;define
      (define (exit-plan!)
        (call 'set-active-tools! (saved-tools state))
        (pi-plan-pop-guard-policy!)
        (commit! initial-state)
      ) ;define
      (define (refine-plan! . args)
        (let ((text
                (or (and (pair? args) (string? (car args)) (car args))
                  (ui 'editor "Refine the plan:" "")
                ) ;or
              ) ;text
             ) ;
          (when
            (and (string? text) (not (string-null? (string-trim-both text))))
            (card!)
            (call 'send-user-message! (string-trim-both text) 'follow-up #t)
          ) ;when
        ) ;let
      ) ;define
      (define (preview-lines-from-markdown)
        (if (string-null? (plan-markdown state))
          (todo-lines state)
          (string-split (plan-markdown state) "\n")
        ) ;if
      ) ;define
      (define (decide-question)
        (vector `(("id" . "decision")
                  ("prompt" . "Plan mode - what next?")
                  ("label" . "Decision")
                  ("options"
                   . ,(vector `(("value" . "execute")
                                ("label" . "Execute the plan (track progress)"))
                        `(("value" . "exit")
                          ("label" . "Exit plan mode without executing"))
                        `(("value" . "stay") ("label" . "Stay in plan mode"))))
                  ("allowOther" . #t))
        ) ;vector
      ) ;define
      (define (decide!)
        (let ((continue? (ui 'preview "plan.md" (preview-lines-from-markdown))))
          (when continue?
            (if (ui 'has-questionnaire)
              (let ((answers (ui 'questionnaire (decide-question))))
                (when (vector? answers)
                  (let ((a (vector-ref answers 0)))
                    (cond
                     ((integer? a) (case a ((0) (execute-plan!)) ((1) (exit-plan!)) ((2) #t)))
                     ((string? a) (refine-plan! a))
                    ) ;cond
                  ) ;let
                ) ;when
              ) ;let
              (let* ((execute "Execute the plan (track progress)")
                     (refine "Refine the plan")
                     (choice (ui 'select
                               "Plan mode - what next?"
                               (list execute "Exit plan mode without executing" "Stay in plan mode" refine)
                             ) ;ui
                     ) ;choice
                    ) ;
                (cond ((equal? choice execute) (execute-plan!))
                      ((equal? choice "Exit plan mode without executing") (exit-plan!))
                      ((equal? choice refine) (refine-plan!))
                ) ;cond
              ) ;let*
            ) ;if
          ) ;when
        ) ;let
      ) ;define
      (define (choose! lines markdown)
        (commit! (accept-plan state lines markdown))
        (decide!)
      ) ;define
      (define (progress! text final?)
        (let ((next (mark-progress state text final?)))
          (cond
           ((and final? (finished? next))
            (call 'send-message!
              "plan-complete"
              (string-append "Plan complete!\n" (string-join (todo-lines next) "\n"))
              #t
              'next-turn
              #f
            ) ;call
            (commit! initial-state)
           ) ;
           ((not (equal? (todos state) (todos next))) (commit! next))
          ) ;cond
        ) ;let
      ) ;define
      (define (finish-execution-run! msg)
        (let ((baseline completed-at-start))
          ;; Consume this run before doing anything that could trigger another one.
          (set! completed-at-start #f)
          (when (and baseline (normal-stop? msg) (not (pi-aborted?)))
            (let* ((text (assistant-text msg #t)) (wait? (waiting? text)))
              (progress! text (not wait?))
              (when
                (and (not wait?) (executing? state) (> (count cdr (todos state)) baseline))
                (call 'send-message!
                  "plan-mode-continue"
                  "Resume the unfinished steps of the current plan. Do not repeat completed steps."
                  #f
                  'follow-up
                  #t
                ) ;call
              ) ;when
            ) ;let*
          ) ;when
        ) ;let
      ) ;define
      (when (planning? state)
        (call 'set-active-tools! (planning-tools (saved-tools state)))
        ;; 从历史快照恢复到 planning 态时补 push 一次只读叠加层，
        ;; 使后续工具调用受 guard 拦截（与运行时 toggle 进入 planning 对齐）。
        (pi-plan-push-guard-policy!)
      ) ;when
      (when
        (and flag
          (planning? state)
          (not
            (any (lambda (e) (equal? (json-ref e "customType") "plan-mode")) entries)
          ) ;not
        ) ;and
        (call 'append-state! "plan-mode" (snapshot state))
      ) ;when
      (when (or flag (planning? state) (executing? state))
        (render!)
      ) ;when
      (lambda (event payload)
        (case event
         ((toggle) (toggle! payload))
         ((todos)
          (ui 'notify
            (if (null? (todos state)) "No todos." (string-join (todo-lines state) "\n"))
          ) ;ui
          #t
         ) ;
         ((before_agent_start)
          (list
            (cons 'system-prompt (prompt (cdr (assq 'system-prompt payload))))
          ) ;list
         ) ;
         ((agent_start)
          (set! completed-at-start (and (executing? state) (count cdr (todos state))))
         ) ;
         ((turn_end)
          (when (executing? state)
            (progress! (assistant-text (cdr (assq 'message payload)) #t) #f)
          ) ;when
         ) ;
         ((agent_end)
          (let* ((msgs (cdr (assq 'messages payload))) (msg (and (pair? msgs) (last msgs))))
            (cond
             ((planning? state)
              (let* ((text (assistant-text msg #t)) (lines (plan-lines text)))
                (when (pair? lines)
                  (choose! lines text)
                ) ;when
              ) ;let*
             ) ;
             ((executing? state) (finish-execution-run! msg))
            ) ;cond
          ) ;let*
         ) ;
        ) ;case
      ) ;lambda
    ) ;define
  ) ;begin
) ;define-library
