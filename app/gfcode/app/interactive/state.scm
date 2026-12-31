;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; <pi-app> 状态层：record 定义与全部字段访问器/修改器集中导出，供 app、render 等子模块共同使用
(define-library (gfcode app interactive state)
  (export %make-pi-app pi-app? pi-app-term %pi-app-term pi-app-screen
    %pi-app-doc %pi-app-chat %pi-app-pending-box pi-app-editor
    %pi-app-extension-ui %pi-app-editor-set! %pi-app-footer pi-app-queue
    %pi-app-handler pi-app-active-selector %pi-app-active-selector-set!
    register-extension-ui-slot-release-hook!
    unregister-extension-ui-slot-release-hook! pi-app-slash-command-menu
    pi-app-completion-menu %pi-app-completion %pi-app-completion-set!
    pi-app-completion-cwd pi-app-completion-query %pi-app-completion-jobs
    pi-app-jobs-chan pi-app-event-chan pi-app-abort-chan pi-app-working
    pi-app-thinking-level %pi-app-thinking-level-set! pi-app-supports-thinking?
    pi-app-available-thinking-levels pi-app-default-thinking-level
    %pi-app-default-thinking-level-set! %pi-app-on-save-thinking-level
    pi-app-model-thinking-levels %pi-app-model-thinking-levels-set!
    pi-app-bash-mode? %pi-app-bash-mode?-set! pi-app-tools-expanded?
    %pi-app-tools-expanded?-set! %pi-app-bash-cards %pi-app-bash-cards-set!
    %pi-app-tool-cards %pi-app-tool-cards-set! %pi-app-pending-bash-count
    %pi-app-pending-bash-count-set! %pi-app-pending-bash-cards
    %pi-app-pending-bash-cards-set! %pi-app-pending-bash-audit-set!
    %pi-app-pending-bash-audit pi-app-thinking-card %pi-app-thinking-card-set!
    pi-app-assistant-card %pi-app-assistant-card-set! pi-app-bash-jobs-chan
    pi-app-bash-abort-chan %pi-app-bash-handler %pi-app-record-sink
    pi-app-session-name %pi-app-session-name-set! %pi-editor-top-border
    pi-app-provider %pi-app-provider-set! pi-app-model %pi-app-model-set!
    pi-app-models %pi-app-models-set! %pi-app-default-model
    %pi-app-default-model-set! %pi-app-on-save-model
    %pi-app-supports-thinking?-set! %pi-app-available-thinking-levels-set!
    pi-app-resume-sessions %pi-app-resume-sessions-set! pi-app-no-session?
    pi-app-scroll-view pi-app-wheel-accelerator pi-app-steering-chan
    pi-app-follow-up-chan %pi-app-steering-pending %pi-app-steering-pending-set!
    %pi-app-follow-up-pending %pi-app-follow-up-pending-set!
    pi-app-hide-thinking? %pi-app-hide-thinking?-set!
    %pi-app-on-save-hide-thinking pi-app-selection %pi-app-selection-set!
    pi-app-selection-set! pi-app-selection-clear! pi-app-selection-active?
    pi-app-flash! pi-app-flash-message pi-app-flash-tick! pi-app-flash-clear!
    pi-app-tokens %pi-app-tokens-set! pi-app-rendered-frame
    %pi-app-rendered-frame-set! pi-app-dock-length %pi-app-dock-length-set!
    pi-app-working-border-row %pi-app-working-border-row-set! pi-app-skills
    pi-app-enable-skill-commands? pi-app-scroll-hint-rect
    %pi-app-scroll-hint-rect-set! pi-app-thinking-level-explicit?
    %pi-app-thinking-level-explicit?-set! pi-app-recovery-card
    %pi-app-recovery-card-set! pi-app-tool-timer-last-tick
    %pi-app-tool-timer-last-tick-set! pi-app-tool-timer-last-tick-set!
    pi-app-request-selection-chan pi-app-exit-requested?
    %pi-app-exit-requested-set! %pi-app-display-jobs %pi-app-diff-run
    %pi-app-history-count %pi-app-history-count-set! %pi-app-diff-run-set!
    %pi-app-markdown %pi-app-markdown-set! pi-app-session-dir
    pi-app-prompt-history-seeded? %pi-app-prompt-history-seeded?-set!
    pi-app-session-file %pi-app-session-file-set! %pi-app-plan-snapshot
    %pi-app-plan-snapshot-set! %pi-app-todos-snapshot
    %pi-app-todos-snapshot-set! %pi-app-plan-pause-pending?
    %pi-app-plan-pause-pending?-set! pi-app-plan-control-chan
    %pi-app-plan-control-chan-set! pi-app-review-control-chan
    %pi-app-review-control-chan-set! %pi-app-review-active?
    %pi-app-review-active?-set! %pi-app-review-user-mode
    %pi-app-review-user-mode-set! %pi-app-review-round %pi-app-review-round-set!
    %pi-app-plan-user-mode %pi-app-plan-user-mode-set! %make-browser-login-state
    browser-login-state? browser-login-state-id browser-login-state-on-close
    browser-login-state-on-url pi-completion-assoc-ref
  ) ;export
  (import (scheme base)
    (only (liii list) remove)
    (liii tui component)
    (liii date-time)
    (gfcode app interactive selection)
    (gfcode app interactive headless-login)
  ) ;import
  (begin
    (define-record-type <browser-login-state>
      (%make-browser-login-state id on-close on-url)
      browser-login-state?
      (id browser-login-state-id)
      (on-close browser-login-state-on-close)
      (on-url browser-login-state-on-url)
    ) ;define-record-type

    (define %extension-ui-slot-release-hooks '())

    (define (register-extension-ui-slot-release-hook! proc)
      (unless (memq proc %extension-ui-slot-release-hooks)
        (set! %extension-ui-slot-release-hooks
          (append %extension-ui-slot-release-hooks (list proc))
        ) ;set!
      ) ;unless
      #t
    ) ;define

    (define (unregister-extension-ui-slot-release-hook! proc)
      (set! %extension-ui-slot-release-hooks
        (remove (lambda (h) (eq? h proc)) %extension-ui-slot-release-hooks)
      ) ;set!
      #t
    ) ;define

    (define* (%pi-app-active-selector-set! app selector (drain-queue? #t))
      (let ((old (pi-app-active-selector app)))
        (let ((data (and (component? old) (component-data old))))
          (when (and (not (eq? old selector)) (headless-login? old))
            (headless-login-close! old)
          ) ;when
          (when (and (not (eq? old selector))
                  (pair? data)
                  (eq? (car data) 'browser-login)
                  (browser-login-state? (cadr data))
                ) ;and
            ((browser-login-state-on-close (cadr data)))
          ) ;when
        ) ;let
        ((%pi-app-completion-jobs app) 'cancel)
        (%pi-app-completion-set! app #f)
        (set-selector! app selector)
        (when (and drain-queue? old (not selector) (not (eq? old selector)))
          (for-each
            (lambda (hook) (catch #t (lambda () (hook app)) (lambda args #f)))
            %extension-ui-slot-release-hooks
          ) ;for-each
        ) ;when
      ) ;let
    ) ;define*

    (define (pi-completion-assoc-ref s k)
      (let ((p (and (pair? s) (assoc k s))))
        (and p (cdr p))
      ) ;let
    ) ;define

    (define (pi-app-completion-menu app)
      (let ((s (%pi-app-completion app)))
        (pi-completion-assoc-ref s 'menu)
      ) ;let
    ) ;define
    (define (pi-app-slash-command-menu app)
      (let ((s (%pi-app-completion app)))
        (and (pi-app-completion-menu app)
          (let ((ctx (pi-completion-assoc-ref s 'context)))
            (and ctx (eq? (car ctx) 'command))
          ) ;let
          (pi-app-completion-menu app)
        ) ;and
      ) ;let
    ) ;define

    (define %pi-editor-top-border #t)

    (define-record-type <pi-app>
      (%make-pi-app term screen doc chat pending-box editor active-selector
        completion completion-cwd completion-query completion-jobs footer queue
        handler jobs-chan event-chan abort-chan working thinking-level
        supports-thinking available-thinking-levels default-thinking-level
        on-save-thinking-level model-thinking-levels bash-mode? tools-expanded?
        bash-cards bash-jobs-chan bash-abort-chan bash-handler record-sink
        session-name provider model models default-model on-save-model
        tool-cards resume-sessions no-session? scroll-view wheel-accelerator
        steering-chan follow-up-chan steering-pending follow-up-pending
        thinking-card assistant-card hide-thinking? on-save-hide-thinking
        selection flash tokens rendered-frame dock-length working-border-row
        skills enable-skill-commands scroll-hint-rect thinking-level-explicit
        recovery-card tool-timer-last-tick request-selection-chan exit-requested
        display-jobs diff-run markdown extension-ui history-count session-dir
        prompt-history-seeded? session-file plan-snapshot plan-pause-pending?
        plan-control-chan review-control-chan review-active? review-user-mode
        review-round todos-snapshot plan-user-mode pending-bash-count
        pending-bash-cards pending-bash-audit
      ) ;%make-pi-app
      pi-app?
      (term pi-app-term)
      (screen pi-app-screen)
      (doc %pi-app-doc)
      (chat %pi-app-chat)
      (pending-box %pi-app-pending-box)
      (extension-ui %pi-app-extension-ui)
      (history-count %pi-app-history-count %pi-app-history-count-set!)
      (editor pi-app-editor %pi-app-editor-set!)
      (active-selector pi-app-active-selector set-selector!)
      (completion %pi-app-completion %pi-app-completion-set!)
      (completion-cwd pi-app-completion-cwd)
      (completion-query pi-app-completion-query)
      (completion-jobs %pi-app-completion-jobs)
      (footer %pi-app-footer)
      (queue pi-app-queue)
      (handler %pi-app-handler)
      (markdown %pi-app-markdown %pi-app-markdown-set!)
      (display-jobs %pi-app-display-jobs)
      (diff-run %pi-app-diff-run %pi-app-diff-run-set!)
      (jobs-chan pi-app-jobs-chan)
      (event-chan pi-app-event-chan)
      (abort-chan pi-app-abort-chan)
      (working pi-app-working)
      (thinking-level pi-app-thinking-level %pi-app-thinking-level-set!)
      (supports-thinking pi-app-supports-thinking? %pi-app-supports-thinking?-set!)
      (available-thinking-levels pi-app-available-thinking-levels
        %pi-app-available-thinking-levels-set!
      ) ;available-thinking-levels
      (default-thinking-level pi-app-default-thinking-level
        %pi-app-default-thinking-level-set!
      ) ;default-thinking-level
      (on-save-thinking-level %pi-app-on-save-thinking-level)
      (model-thinking-levels pi-app-model-thinking-levels
        %pi-app-model-thinking-levels-set!
      ) ;model-thinking-levels
      (bash-mode? pi-app-bash-mode? %pi-app-bash-mode?-set!)
      (tools-expanded? pi-app-tools-expanded? %pi-app-tools-expanded?-set!)
      (bash-cards %pi-app-bash-cards %pi-app-bash-cards-set!)
      (bash-jobs-chan pi-app-bash-jobs-chan)
      (bash-abort-chan pi-app-bash-abort-chan)
      (bash-handler %pi-app-bash-handler)
      (record-sink %pi-app-record-sink)
      (tool-cards %pi-app-tool-cards %pi-app-tool-cards-set!)
      (session-name pi-app-session-name %pi-app-session-name-set!)
      (provider pi-app-provider %pi-app-provider-set!)
      (model pi-app-model %pi-app-model-set!)
      (models pi-app-models %pi-app-models-set!)
      (default-model %pi-app-default-model %pi-app-default-model-set!)
      (on-save-model %pi-app-on-save-model)
      (resume-sessions pi-app-resume-sessions %pi-app-resume-sessions-set!)
      (no-session? pi-app-no-session?)
      (scroll-view pi-app-scroll-view)
      (wheel-accelerator pi-app-wheel-accelerator)
      (steering-chan pi-app-steering-chan)
      (follow-up-chan pi-app-follow-up-chan)
      (steering-pending %pi-app-steering-pending %pi-app-steering-pending-set!)
      (follow-up-pending %pi-app-follow-up-pending %pi-app-follow-up-pending-set!)
      (thinking-card pi-app-thinking-card %pi-app-thinking-card-set!)
      (assistant-card pi-app-assistant-card %pi-app-assistant-card-set!)
      (hide-thinking? pi-app-hide-thinking? %pi-app-hide-thinking?-set!)
      (on-save-hide-thinking %pi-app-on-save-hide-thinking)
      (selection pi-app-selection %pi-app-selection-set!)
      (flash %pi-app-flash %pi-app-flash-set!)
      (tokens pi-app-tokens %pi-app-tokens-set!)
      (rendered-frame pi-app-rendered-frame %pi-app-rendered-frame-set!)
      (dock-length pi-app-dock-length %pi-app-dock-length-set!)
      (working-border-row pi-app-working-border-row %pi-app-working-border-row-set!)
      (skills pi-app-skills)
      (enable-skill-commands pi-app-enable-skill-commands?)
      (scroll-hint-rect pi-app-scroll-hint-rect %pi-app-scroll-hint-rect-set!)
      (thinking-level-explicit pi-app-thinking-level-explicit?
        %pi-app-thinking-level-explicit?-set!
      ) ;thinking-level-explicit
      (recovery-card pi-app-recovery-card %pi-app-recovery-card-set!)
      (tool-timer-last-tick pi-app-tool-timer-last-tick
        %pi-app-tool-timer-last-tick-set!
      ) ;tool-timer-last-tick
      (request-selection-chan pi-app-request-selection-chan)
      (exit-requested pi-app-exit-requested? %pi-app-exit-requested-set!)
      (session-dir pi-app-session-dir)
      (prompt-history-seeded? pi-app-prompt-history-seeded?
        %pi-app-prompt-history-seeded?-set!
      ) ;prompt-history-seeded?
      (session-file pi-app-session-file %pi-app-session-file-set!)
      (plan-snapshot %pi-app-plan-snapshot %pi-app-plan-snapshot-set!)
      (plan-pause-pending? %pi-app-plan-pause-pending?
        %pi-app-plan-pause-pending?-set!
      ) ;plan-pause-pending?
      (plan-control-chan pi-app-plan-control-chan %pi-app-plan-control-chan-set!)
      (review-control-chan pi-app-review-control-chan
        %pi-app-review-control-chan-set!
      ) ;review-control-chan
      (review-active? %pi-app-review-active? %pi-app-review-active?-set!)
      (review-user-mode %pi-app-review-user-mode %pi-app-review-user-mode-set!)
      (review-round %pi-app-review-round %pi-app-review-round-set!)
      (todos-snapshot %pi-app-todos-snapshot %pi-app-todos-snapshot-set!)
      (plan-user-mode %pi-app-plan-user-mode %pi-app-plan-user-mode-set!)
      (pending-bash-count %pi-app-pending-bash-count %pi-app-pending-bash-count-set!)
      (pending-bash-cards %pi-app-pending-bash-cards %pi-app-pending-bash-cards-set!)
      (pending-bash-audit %pi-app-pending-bash-audit %pi-app-pending-bash-audit-set!)
    ) ;define-record-type
    (define %pi-app-term pi-app-term)
    (define pi-app-tool-timer-last-tick-set! %pi-app-tool-timer-last-tick-set!)
    (define (pi-app-selection-set! app sel)
      (%pi-app-selection-set! app sel)
    ) ;define
    (define (pi-app-selection-clear! app)
      (%pi-app-selection-set! app #f)
    ) ;define
    (define (pi-app-selection-active? app)
      (and (pi-app-selection app) (selection-active? (pi-app-selection app)))
    ) ;define

    (define* (pi-app-flash! app message (duration-ms 1000))
      (%pi-app-flash-set! app
        (cons message (+ (current-monotonic-millis) duration-ms))
      ) ;%pi-app-flash-set!
    ) ;define*

    (define (pi-app-flash-clear! app)
      (%pi-app-flash-set! app #f)
    ) ;define
    (define (pi-app-flash-message app)
      (let ((f (%pi-app-flash app)))
        (if (and (pair? f) (< (current-monotonic-millis) (cdr f))) (car f) #f)
      ) ;let
    ) ;define
    (define (pi-app-flash-tick! app)
      (let ((f (%pi-app-flash app)))
        (if (and (pair? f) (>= (current-monotonic-millis) (cdr f)))
          (begin
            (%pi-app-flash-set! app #f)
            #t
          ) ;begin
          #f
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
