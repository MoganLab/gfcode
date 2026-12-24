;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
(define-library (gfcode app interactive app)
  (export make-pi-app pi-app? pi-app-term pi-app-screen pi-app-editor
    pi-app-queue pi-app-chat pi-app-render! pi-app-submit!
    pi-app-submit-initial! pi-app-drain-queue! pi-app-add-user-message!
    pi-app-add-tool-result! pi-app-add-assistant-text! pi-app-add-retry-message!
    pi-app-jobs-chan pi-app-event-chan pi-app-abort-chan pi-app-poll-events!
    pi-app-plan-control-chan pi-app-working pi-app-working-tick!
    pi-app-review-control-chan %pi-app-review-active?
    %pi-app-review-active?-set! %pi-app-review-user-mode
    %pi-app-review-user-mode-set! %pi-app-review-round %pi-app-review-round-set!
    %pi-app-plan-user-mode %pi-app-plan-user-mode-set! pi-app-thinking-level
    pi-app-supports-thinking? pi-app-cycle-thinking! pi-app-bash-mode?
    pi-app-active-selector pi-app-slash-command-menu pi-app-handle-input!
    pi-app-default-thinking-level pi-app-tools-expanded?
    pi-app-toggle-tool-output! pi-app-bash-jobs-chan pi-app-run-bash!
    pi-app-provider pi-app-model pi-app-models %pi-app-job-payload pi-app-footer
    pi-app-available-thinking-levels pi-app-resume-command?
    pi-app-submit-resume! pi-app-handle-resume-event! pi-app-scroll-view
    pi-app-scroll-up! pi-app-scroll-down! pi-app-scroll-top!
    pi-app-scroll-bottom! pi-app-scroll-line-up! pi-app-scroll-line-down!
    pi-app-frame-lines pi-app-transcript-lines pi-app-wheel-accelerator
    pi-app-handle-mouse! pi-app-handle-mouse-events! pi-app-toggle-thinking!
    pi-app-hide-thinking? pi-app-selection pi-app-selection-set!
    pi-app-selection-clear! pi-app-selection-active? pi-app-tokens
    pi-app-thinking-level-explicit? pi-app-recovery-card pi-app-tool-timer-tick!
    pi-app-has-pending-bash-tool? %tool-timer-frame-interval-ms
  ) ;export
  (import (scheme base)
    (liii pi ai models defaults)
    (scheme file)
    (liii base)
    (liii go)
    (liii time)
    (liii date-time)
    (liii string)
    (liii list)
    (liii os)
    (liii tui)
    (liii pi agent queue)
    (liii pi code core session-stats)
    (liii pi code core context-usage)
    (gfcode app interactive state)
    (gfcode app interactive render)
    (gfcode app interactive thinking)
    (liii pi ai thinking)
    (only (liii pi ai thinking) pi-clamp-thinking-level)
    (gfcode app interactive working)
    (gfcode app interactive worker)
    (gfcode app interactive worker-spawn)
    (gfcode app interactive extension-ui)
    (gfcode app interactive extension-ui-state)
    (liii pi code core extensions render)
    (gfcode question interactive)
    (gfcode app interactive plan-save)
    (gfcode app interactive diff-worker)
    (gfcode app interactive bash)
    (gfcode app interactive app-bash)
    (gfcode app interactive app-tool-timer)
    (gfcode app interactive app-events)
    (gfcode app interactive app-history)
    (gfcode app interactive app-name)
    (gfcode app interactive app-session)
    (gfcode app interactive app-thinking)
    (gfcode app interactive app-model)
    (gfcode app interactive app-resume)
    (gfcode app interactive app-submit)
    (gfcode app interactive app-completion)
    (gfcode app interactive app-prompt-history)
    (gfcode app interactive completion-jobs)
    (gfcode app interactive app-mouse)
    (gfcode app interactive common)
    (gfcode app interactive header)
    (gfcode app interactive footer)
  ) ;import
  (begin
    (register-extension-component-factory!
      (make-extension-component-factory "questionnaire"
        :source "question"
        :make
        (lambda (args done)
          (make-questionnaire-component (if (pair? args) (list->vector (car args)) #())
            done
          ) ;make-questionnaire-component
        ) ;lambda
      ) ;make-extension-component-factory
    ) ;register-extension-component-factory!
    (register-extension-component-factory! (plan-save-extension-factory))
    (define (pi-app-footer app)
      (%pi-app-footer app)
    ) ;define
    (define (pi-app-working-tick! app)
      (let ((q (pi-app-queue app)) (ind (pi-app-working app)))
        (if (not (pi-queue-busy? q))
          (begin
            (working-reset! ind)
            #f
          ) ;begin
          (let ((now (current-monotonic-millis)))
            (cond ((not (working-last-tick ind))
                   (working-reset! ind)
                   (working-last-tick-set! ind now)
                   (pi-app-render! app)
                   #t
                  ) ;
                  ((>= (- now (working-last-tick ind)) %working-frame-interval-ms)
                   (working-advance! ind)
                   (working-last-tick-set! ind now)
                   (if (%pi-app-render-working-border! app) #t (begin (pi-app-render! app) #t))
                  ) ;
                  (else #f)
            ) ;cond
          ) ;let
        ) ;if
      ) ;let
    ) ;define
    (define* (pi-app-handle-input! app key (is-windows (os-windows?)))
      (let ((selector (pi-app-active-selector app))
            (menu (pi-app-completion-menu app))
            (ed (pi-app-editor app))
           ) ;
        (cond (selector (component-handle-input selector key))
              ((and (eq? key (if is-windows 'alt-q 'alt-enter)) (not menu))
               (let ((text (string-trim (editor-expanded-text ed))))
                 (unless (string-null? text)
                   (history-push! (editor-history ed) text)
                   (editor-set-text! ed "")
                   (pi-app-submit! app text 'follow-up)
                 ) ;unless
                 #t
               ) ;let
              ) ;
              (else
                (when (and (not menu) (memq key '(up ctrl-p)))
                  (pi-app-seed-prompt-history! app)
                ) ;when
                (completion-input! app ed key pi-app-submit!)
              ) ;else
        ) ;cond
      ) ;let
    ) ;define*
    (define (pi-app-handle-mouse! app event)
      (pi-app-handle-mouse-events! app (list event))
    ) ;define
    (define (pi-app-handle-mouse-events! app events)
      (let ((acc (pi-app-wheel-accelerator app))
            (batch-now (current-monotonic-millis))
            (delta 0)
            (handled? #f)
           ) ;
        (for-each
          (lambda (ev)
            (let ((now (or (mouse-event-time ev) batch-now)))
              (if (pi-app-handle-scroll-hint-mouse! app ev)
                (set! handled? #t)
                (case (mouse-event-type ev)
                      ((wheel-up)
                       (set! delta (- delta (wheel-scroll-next! acc -1 now)))
                       (set! handled? #t)
                      ) ;
                      ((wheel-down)
                       (set! delta (+ delta (wheel-scroll-next! acc 1 now)))
                       (set! handled? #t)
                      ) ;
                      ((press drag release)
                       (when (pi-app-handle-selection-mouse! app ev)
                         (set! handled? #t)
                       ) ;when
                      ) ;
                      ((click)
                       (when (pi-app-handle-selection-mouse! app ev)
                         (set! handled? #t)
                       ) ;when
                       (when (pi-app-dispatch-mouse! app ev)
                         (set! handled? #t)
                       ) ;when
                      ) ;
                      (else #f)
                ) ;case
              ) ;if
            ) ;let
          ) ;lambda
          events
        ) ;for-each
        (unless (zero? delta)
          (scroll-view-scroll-by! (pi-app-scroll-view app) delta)
        ) ;unless
        handled?
      ) ;let
    ) ;define
    (define (%make-pi-record-sink record-sink jobs-chan)
      (or record-sink
        (lambda (command text code)
          (catch #t
            (lambda ()
              (and (chan-send! jobs-chan (list 'bash_record command text code) 1000) #t)
            ) ;lambda
            (lambda (tag . args)
              (error tag (if (pair? args) (car args) "bash_record send failed"))
            ) ;lambda
          ) ;catch
        ) ;lambda
      ) ;or
    ) ;define
    (define (%make-pi-editor app thinking-level)
      (make-editor ""
        :multiline        #t
        :submit-on-enter? #t
        :top-border       %pi-editor-top-border
        :bottom-border    #t
        :border-color     (pi-thinking-border-color thinking-level)
        :focused          #t
        :on-submit        (lambda (_ txt) (pi-app-submit! app txt))
        :on-change (lambda (ed txt) (%pi-app-editor-on-change app ed txt))
      ) ;make-editor
    ) ;define
    (define* (make-pi-app (terminal #f)
               (handler #f)
               (bash-handler #f)
               (bash-jobs-chan #f)
               (record-sink #f)
               (provider #f)
               (model #f)
               (thinking-level #f)
               (supports-thinking #t)
               (available-thinking-levels #f)
               (default-thinking-level #f)
               (on-save-thinking-level #f)
               (model-thinking-levels '())
               (session-name #f)
               (models '())
               (default-model #f)
               (on-save-model #f)
               (session-file #f)
               (session-dir #f)
               (resume-sessions #f)
               (no-session? #f)
               (hide-thinking #f)
               (on-save-hide-thinking #f)
               (tokens #f)
               (context-window #f)
               (skills '())
               (enable-skill-commands #t)
               (thinking-level-explicit #f)
               (cwd (getcwd))
               (completion-query #f)
               (completion-jobs (make-completion-jobs))
             ) ;make-pi-app
      (let* ((actual-term (or terminal (make-standard-terminal)))
             (screen (make-alt-screen actual-term))
             (header (make-pi-header))
             (chat (make-container))
             (pending-box (make-container))
             (doc (make-container))
             (branch (detect-git-branch))
             (available-levels (or available-thinking-levels '()))
             (tl (and (pair? available-levels)
                   (pi-clamp-thinking-level thinking-level available-levels)
                 ) ;and
             ) ;tl
             (actual-tokens
               (or tokens
                 (if (and session-file (string? session-file) (file-exists? session-file))
                   (pi-session-stats-tokens (pi-get-session-stats session-file))
                   (make-pi-session-token-stats 0 0 0 0)
                 ) ;if
               ) ;or
             ) ;actual-tokens
             (provider (or provider PI_DEFAULT_PROVIDER))
             (model (or model (pi-provider-default-model provider) ""))
             (footer (make-pi-footer
                       :branch            branch
                       :provider          provider
                       :model             model
                       :thinking-level    tl
                       :supports-thinking supports-thinking
                       :session-name      session-name
                       :context-window    context-window
                     ) ;make-pi-footer
             ) ;footer
             (queue (make-pi-message-queue))
             (ui-answers (make-chan 1))
             (jobs-chan (make-chan 16))
             (event-chan (make-chan 32))
             (abort-chan (make-chan 1))
             (actual-bash-jobs-chan (or bash-jobs-chan (make-chan 16)))
             (display-jobs (make-chan 16))
             (bash-abort-chan (make-chan 1))
             (steering-chan (make-chan 16))
             (follow-up-chan (make-chan 16))
             (request-selection-chan (make-chan 16))
             (plan-control-chan (make-chan 16))
             (review-control-chan (make-chan 16))
             (actual-record-sink (%make-pi-record-sink record-sink jobs-chan))
             (app (%make-pi-app actual-term
                    screen
                    doc
                    chat
                    pending-box
                    #f
                    #f
                    #f
                    cwd
                    completion-query
                    completion-jobs
                    footer
                    queue
                    handler
                    jobs-chan
                    event-chan
                    abort-chan
                    (make-working-indicator)
                    tl
                    supports-thinking
                    available-levels
                    default-thinking-level
                    on-save-thinking-level
                    model-thinking-levels
                    #f
                    #f
                    '()
                    actual-bash-jobs-chan
                    bash-abort-chan
                    bash-handler
                    actual-record-sink
                    session-name
                    provider
                    model
                    (or models '())
                    default-model
                    on-save-model
                    '()
                    resume-sessions
                    (and no-session? #t)
                    (make-scroll-view doc)
                    (make-wheel-scroll-accelerator)
                    steering-chan
                    follow-up-chan
                    '()
                    '()
                    #f
                    #f
                    (and hide-thinking #t)
                    on-save-hide-thinking
                    #f
                    #f
                    actual-tokens
                    #f
                    #f
                    #f
                    skills
                    (and enable-skill-commands #t)
                    #f
                    (and thinking-level-explicit #t)
                    #f
                    #f
                    request-selection-chan
                    #f
                    display-jobs
                    #f
                    #f
                    (make-extension-ui-state ui-answers)
                    0
                    session-dir
                    #f
                    session-file
                    #f
                    #f
                    plan-control-chan
                    review-control-chan
                    #f
                    #f
                    #f
                    #f
                    #f
                    0
                    #f
                    #f
                  ) ;%make-pi-app
             ) ;app
             (ed (%make-pi-editor app tl))
            ) ;
        (when (> (pi-session-token-stats-total actual-tokens) 0)
          (pi-footer-set-token-stats! footer
            actual-tokens
            #f
            (pi-session-context-usage session-file (pi-footer-context-window footer))
          ) ;pi-footer-set-token-stats!
        ) ;when
        (container-add! doc header)
        (container-add! doc chat)
        (%pi-app-editor-set! app ed)
        (pi-app-rebuild-history! app session-file)
        (unless handler
          (%pi-worker-spawn! "display" %pi-display-worker display-jobs event-chan)
          (%pi-worker-spawn! "agent"
            pi-tui-agent-worker
            jobs-chan
            event-chan
            abort-chan
            session-file
            steering-chan
            follow-up-chan
            request-selection-chan
            display-jobs
            ui-answers
            (pi-app-plan-control-chan app)
            (pi-app-review-control-chan app)
          ) ;%pi-worker-spawn!
        ) ;unless
        (unless (or bash-handler bash-jobs-chan)
          (%pi-worker-spawn! "bash" pi-bash-worker actual-bash-jobs-chan
            event-chan bash-abort-chan
          ) ;%pi-worker-spawn!
        ) ;unless
        app
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
