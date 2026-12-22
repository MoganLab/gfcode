(define-library (gfcode code-review fix-todo)
  (export review-fix-todo)
  (import (scheme base)
    (liii string)
    (liii pi ai message)
    (liii pi code core extensions)
    (liii pi code modes output)
    (gfcode code-review fix-state)
    (gfcode code-review fix-todo-view)
  ) ;import
  (begin
    (define sessions '())

    (define (make-batch state)
      (list (cons 'state state) (cons 'turn-id #f))
    ) ;define

    (define (find-session ctx)
      (let loop
        ((xs sessions))
        (cond ((null? xs) #f)
              ((eq? (caar xs) ctx) (cdr (car xs)))
              (else (loop (cdr xs)))
        ) ;cond
      ) ;let
    ) ;define

    (define (put-session! ctx cell)
      (let ((entry (assq ctx sessions)))
        (if entry (set-cdr! entry cell) (set! sessions (cons (cons ctx cell) sessions)))
      ) ;let
    ) ;define

    (define (batch-state cell)
      (and cell (cdr (assq 'state cell)))
    ) ;define

    (define (set-batch-state! cell state)
      (set-cdr! (assq 'state cell) state)
    ) ;define

    (define (batch-turn-id cell)
      (and cell (cdr (assq 'turn-id cell)))
    ) ;define

    (define (set-batch-turn-id! cell turn-id)
      (set-cdr! (assq 'turn-id cell) turn-id)
    ) ;define

    (define (%notify! ctx text)
      (cond ((procedure? (extension-context-notify ctx))
             ((extension-context-notify ctx) text)
            ) ;
            (else
              (let ((entry (assq 'ui (extension-context-extra ctx))))
                (when (and entry (procedure? (cdr entry)))
                  ((cdr entry) 'notify text)
                ) ;when
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (%message-text msg)
      (let ((content (pi-message-field msg 'content '())))
        (cond ((string? content) content)
              ((list? content) (pi-content-text content))
              ((vector? content) (pi-content-text content))
              (else "")
        ) ;cond
      ) ;let
    ) ;define

    (define (%assistant-message? msg)
      (and msg
        (let ((role (pi-message-field msg 'role #f)))
          (or (equal? role "assistant") (eq? role 'assistant))
        ) ;let
      ) ;and
    ) ;define

    (define (%stop-reason msg)
      (pi-message-field msg 'stopReason (pi-message-field msg 'stop-reason #f))
    ) ;define

    (define (%aborted-message? msg)
      (equal? (%stop-reason msg) "aborted")
    ) ;define

    (define (%last-assistant msgs)
      (let loop
        ((xs (if (list? msgs) (reverse msgs) '())))
        (cond ((null? xs) #f)
              ((%assistant-message? (car xs)) (car xs))
              (else (loop (cdr xs)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%turn-end! ctx cell payload)
      (let ((state (batch-state cell)))
        (when state
          (let* ((turn-entry (and (list? payload) (assq 'turn payload)))
                 (turn-id (and turn-entry (cdr turn-entry)))
                 (msg-entry (and (list? payload) (assq 'message payload)))
                 (m (and msg-entry (cdr msg-entry)))
                 (text (and (%assistant-message? m) (%message-text m)))
                ) ;
            (when
              (and turn-id (not (equal? turn-id (batch-turn-id cell))))
              (set-batch-turn-id! cell turn-id)
            ) ;when
            (when (and text (not (string-null? text)))
              (let ((next (review-fix-state-apply-text state text)))
                (set-batch-state! cell next)
                (review-fix-todo-render! ctx next)
              ) ;let
            ) ;when
          ) ;let*
          #t
        ) ;when
      ) ;let
    ) ;define

    (define (%session-start! ctx)
      (unless (extension-context? ctx)
        (error 'type-error "review-fix-todo: ctx must be an extension-context" ctx)
      ) ;unless
      (put-session! ctx #f)
      (review-fix-todo-clear! ctx)
      #t
    ) ;define

    (define (%start! ctx selected)
      (unless (extension-context? ctx)
        (error 'type-error "review-fix-todo: ctx must be an extension-context" ctx)
      ) ;unless
      (if (not (pair? selected))
        #f
        (let ((state (make-review-fix-state selected)))
          (put-session! ctx (make-batch state))
          (review-fix-todo-render! ctx state)
        ) ;let
      ) ;if
    ) ;define

    (define (%settle-clear! ctx state summary?)
      (when summary?
        (%notify! ctx (review-fix-todo-summary (review-fix-state-finish state)))
      ) ;when
      (put-session! ctx #f)
      (review-fix-todo-clear! ctx)
      #t
    ) ;define

    (define (%agent-end! ctx cell payload)
      (let ((state (and cell (batch-state cell))))
        (if (not state)
          #f
          (let* ((msgs-entry (and (list? payload) (assq 'messages payload)))
                 (msg (%last-assistant (and msgs-entry (cdr msgs-entry))))
                 (turn-entry (and (list? payload) (assq 'turn payload)))
                 (turn-id (and turn-entry (cdr turn-entry)))
                 (same-batch? (or (not turn-id) (equal? turn-id (batch-turn-id cell))))
                ) ;
            (if (not same-batch?)
              #f
              (let* ((text (and msg (%message-text msg)))
                     (with-last
                       (if (and text (not (string-null? text)))
                         (review-fix-state-apply-text state text)
                         state
                       ) ;if
                     ) ;with-last
                     (final-state (if (%aborted-message? msg) (review-fix-state-abort with-last) with-last)
                     ) ;final-state
                    ) ;
                (%settle-clear! ctx final-state #t)
              ) ;let*
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (review-fix-todo op ctx data)
      (let ((cell (and (extension-context? ctx) (find-session ctx))))
        (case op
         ((session_start) (%session-start! ctx))
         ((start) (%start! ctx data))
         ((turn_end) (and cell (%turn-end! ctx cell data) #t))
         ((agent_end) (%agent-end! ctx cell data))
         ((abort)
          (let ((state (batch-state cell)))
            (if state (%settle-clear! ctx state #t) #f)
          ) ;let
         ) ;
         ((clear) (and cell (batch-state cell) (%settle-clear! ctx #f #f)))
         ((review_fix_clear) (review-fix-todo 'clear ctx #f))
         (else #f)
        ) ;case
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
