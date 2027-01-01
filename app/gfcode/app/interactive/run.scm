;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive run)
  (export pi-app-run pi-app-print-transcript! pi-app-abort-inflight!
    pi-app-copy-selection!
  ) ;export
  (import (scheme base)
    (liii go)
    (liii time)
    (liii date-time)
    (liii list)
    (liii string)
    (liii tui)
    (liii tui clipboard)
    (liii pi agent queue)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui)
    (gfcode app interactive selection)
    (gfcode app interactive app)
    (gfcode app interactive worker-spawn)
    (gfcode app interactive app-bash)
    (gfcode app interactive app-queue)
    (gfcode app interactive app-view)
    (gfcode app interactive render)
    (gfcode app interactive app-mouse)
    (gfcode app interactive app-events)
    (gfcode app interactive app-thinking)
    (gfcode app interactive plan-constants)
    (gfcode app interactive model-selector)
    (gfcode app interactive session-selector)
    (gfcode app interactive app-completion)
    (gfcode app interactive common)
    (gfcode app interactive exit-summary)
    (gfcode app interactive bg-cleanup)
    (gfcode view preview)
    (gfcode app interactive app-plan-review)
  ) ;import
  (begin

    (define (%wheel-event? event)
      (memq (mouse-event-type event) '(wheel-up wheel-down))
    ) ;define

    (define (%mouse-batch app term first)
      (if (pi-app-active-selector app)
        (list first)
        (cons first (terminal-drain-mouse-events term))
      ) ;if
    ) ;define

    (define (%prefix-line line)
      (string-append "\r\x1b;[2K" line)
    ) ;define

    (define (%format-transcript lines)
      (let ((body (string-join (map %prefix-line lines) "\r\n")))
        (string-append "\x1b;[?2026h" "\x1b;[?7l" body "\x1b;[0m\x1b;[?7h\r\n"
          "\x1b;[?2026l"
        ) ;string-append
      ) ;let
    ) ;define

    (define (pi-app-print-transcript! app)
      (let ((term (pi-app-term app)))
        (when (standard-terminal? term)
          (catch #t
            (lambda ()
              (let ((lines (pi-app-transcript-lines app (%pi-app-history-count app))))
                (unless (null? lines)
                  (terminal-write term (%format-transcript lines))
                  (terminal-flush term)
                ) ;unless
              ) ;let
            ) ;lambda
            (lambda args #f)
          ) ;catch
        ) ;when
      ) ;let
    ) ;define

    (define %pi-app-exit-grace-ms 300)

    (define* (pi-app-abort-inflight! app (grace-ms %pi-app-exit-grace-ms))
      (let ((q (pi-app-queue app)))
        (pi-queue-restore-all! q)
        (if (pi-queue-idle? q)
          #t
          (begin
            (%pi-app-send-abort-signals! app q)
            (let ((deadline (+ (current-monotonic-millis) grace-ms)))
              (let loop
                ()
                (cond ((pi-queue-idle? q) #t)
                      ((>= (current-monotonic-millis) deadline) #f)
                      (else (pi-app-poll-events! app) (sleep 0.02) (loop))
                ) ;cond
              ) ;let
            ) ;let
          ) ;begin
        ) ;if
      ) ;let
    ) ;define*

    (define (pi-app-force-exit)
      (emergency-exit 0)
    ) ;define

    (define (%pi-app-handle-paste! app clipboard-reader clipboard-image-reader)
      (let ((content (or (clipboard-image-reader) (clipboard-reader))))
        (when (and (string? content) (not (string-null? content)))
          (pi-app-handle-input! app (string-append "\x1b;[200~" content "\x1b;[201~"))
        ) ;when
      ) ;let
    ) ;define

    (define (idle-sleep! app q)
      (let ((ms (min ((%pi-app-completion-jobs app) 'delay) (if (pi-queue-busy? q) 10 50)))
           ) ;
        (sleep (/ ms 1000.0))
      ) ;let
    ) ;define
    (define* (pi-app-run app
               (initial-msg "")
               (rest-msgs '())
               (force-exit pi-app-force-exit)
               (clipboard-reader native-clipboard-text)
               (clipboard-image-reader native-clipboard-image-path)
               (on-first-frame #f)
             ) ;pi-app-run
      (let* ((term (pi-app-term app))
             (ed (pi-app-editor app))
             (q (pi-app-queue app))
             (watcher (make-branch-watcher (pi-app-event-chan app) (detect-git-dir)))
            ) ;
        (dynamic-wind (lambda ()
                        (terminal-enter-raw-mode! term)
                        (terminal-set-paste-mode! #t)
                        (terminal-write term "\x1b;[?2004h")
                        (terminal-enter-alt-screen! term)
                        (terminal-mouse-mode! term #t)
                        (terminal-hide-cursor! term)
                        (pi-app-render! app)
                        (when on-first-frame
                          (on-first-frame)
                        ) ;when
                      ) ;lambda
          (lambda ()
            (pi-app-submit-initial! app initial-msg rest-msgs)
            (let loop
              ()
              (pi-worker-spawn-poll-errors!)
              (pi-app-poll-events! app)
              (when (and (%pi-app-plan-pause-pending? app) (pi-queue-idle? (pi-app-queue app)))
                (%pi-app-plan-pause-pending?-set! app #f)
                (pi-app-submit! app (string-append "/plan " plan-replan-arg))
              ) ;when
              (when (completion-poll! app)
                (pi-app-render! app)
              ) ;when
              (%pi-app-handle-resize! app)
              (let ((k (terminal-poll-key term)))
                (cond ((pi-app-exit-requested? app) #t)
                      ((and (not (pi-app-active-selector app)) (eq? k 'ctrl-c))
                       (cond ((pi-app-selection-active? app)
                              (when (pi-app-copy-selection! app)
                                (pi-app-render! app)
                              ) ;when
                              (loop)
                             ) ;
                             (else (unless (string-null? (editor-text ed))
                                     (editor-set-text! ed "")
                                   ) ;unless
                               (pi-app-render! app)
                               (loop)
                             ) ;else
                       ) ;cond
                      ) ;
                      ((and (not (pi-app-active-selector app)) (eq? k 'ctrl-v))
                       (%pi-app-handle-paste! app clipboard-reader clipboard-image-reader)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app))
                         (eq? k 'ctrl-d)
                         (string-null? (editor-text ed))
                       ) ;and
                       #t
                      ) ;
                      ((and (eq? k 'escape) (pi-app-view-active? app))
                       (pi-app-handle-view-escape! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (eq? k 'escape)
                         (let ((sel (pi-app-active-selector app)))
                           (or (extension-ui-escape-no-abort? sel) (extension-ui-escape-disabled? sel))
                         ) ;let
                       ) ;and
                       (pi-app-handle-input! app k)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (eq? k 'escape)
                         (or (pi-queue-busy? q) (pi-app-bash-running? app))
                         (read-only-preview? (pi-app-active-selector app))
                       ) ;and
                       (pi-app-handle-input! app k)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (eq? k 'escape)
                         (or (pi-queue-busy? q) (pi-app-bash-running? app))
                         (pi-app-plan-review-active? app)
                       ) ;and
                       (pi-app-handle-input! app k)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (eq? k 'escape) (model-selector? (pi-app-active-selector app)))
                       (pi-app-handle-input! app k)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (eq? k 'escape)
                         (or (pi-queue-busy? q) (pi-app-bash-running? app))
                         (or (pi-app-active-selector app) (%pi-app-completion app))
                       ) ;and
                       (pi-app-handle-escape! app)
                       (pi-app-handle-input! app k)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app))
                         (not (%pi-app-completion app))
                         (eq? k 'escape)
                       ) ;and
                       (pi-app-handle-escape! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app))
                         (not (pi-app-completion-menu app))
                         (eq? k 'alt-up)
                       ) ;and
                       (%pi-app-restore-to-editor! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app)) (eq? k 'shift-tab))
                       (pi-app-cycle-thinking! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app)) (eq? k 'ctrl-t))
                       (pi-app-toggle-thinking! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app))
                         (not (pi-app-completion-menu app))
                         (eq? k 'page-up)
                       ) ;and
                       (pi-app-scroll-up! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app))
                         (not (pi-app-completion-menu app))
                         (eq? k 'page-down)
                       ) ;and
                       (pi-app-scroll-down! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app)) (eq? k 'shift-ctrl-up))
                       (pi-app-scroll-line-up! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app)) (eq? k 'shift-ctrl-down))
                       (pi-app-scroll-line-down! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app)) (eq? k 'ctrl-home))
                       (pi-app-scroll-top! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (not (pi-app-active-selector app)) (eq? k 'ctrl-end))
                       (pi-app-scroll-bottom! app)
                       (pi-app-render! app)
                       (loop)
                      ) ;
                      ((and (mouse-event? k) (or (not (pi-app-active-selector app)) (%wheel-event? k)))
                       (when (pi-app-handle-mouse-events! app (%mouse-batch app term k))
                         (pi-app-render! app)
                       ) ;when
                       (loop)
                      ) ;
                      ((eq? k 'ctrl-o) (pi-app-toggle-tool-output! app) (pi-app-render! app) (loop))
                      ((memq k '(shift-ctrl-c ctrl-shift-c shift-ctrl-C alt-c
                                  alt-C))
                       (when (pi-app-copy-selection! app)
                         (pi-app-render! app)
                       ) ;when
                       (loop)
                      ) ;
                      ((not k)
                       (pi-app-working-tick! app)
                       (when (pi-app-flash-tick! app)
                         (pi-app-render! app)
                       ) ;when
                       (pi-app-tool-timer-tick! app)
                       (let* ((sel (pi-app-active-selector app))
                              (step (and (session-selector? sel) (session-selector-step-index! sel)))
                             ) ;
                         (when (eq? step 'updated)
                           (pi-app-render! app)
                         ) ;when
                         (unless step
                           (idle-sleep! app q)
                         ) ;unless
                       ) ;let*
                       (loop)
                      ) ;
                      (else (pi-app-handle-input! app k) (pi-app-render! app) (loop))
                ) ;cond
              ) ;let
            ) ;let
          ) ;lambda
          (lambda ()
           ((%pi-app-completion-jobs app) 'close)
           (dismiss-extension-ui-requests! app)
           (dismiss-extension-custom! app)
           (chan-close! (%pi-app-display-jobs app))
           (let ((settled (pi-app-abort-inflight! app)))
             (catch #t (lambda () (terminal-mouse-mode! term #f)) (lambda (tag . args) #f))
             (catch #t (lambda () (terminal-exit-alt-screen! term)) (lambda (tag . args) #f))
             (%pi-app-active-selector-set! app #f)
             (pi-app-print-transcript! app)
             (pi-app-print-exit-summary! app term)
             (pi-app-cleanup-bg-jobs! term)
             (terminal-write term "\x1b;[?2004l\r\n")
             (terminal-set-paste-mode! #f)
             (terminal-show-cursor! term)
             (terminal-exit-raw-mode! term)
             (terminal-flush term)
             (catch #t
               (lambda ()
                 (chan-close! (pi-app-bash-jobs-chan app))
                 (chan-close! (pi-app-jobs-chan app))
               ) ;lambda
               (lambda args #f)
             ) ;catch
             (stop-branch-watcher! watcher)
             (unless settled
               (force-exit)
             ) ;unless
           ) ;let
          ) ;lambda
        ) ;dynamic-wind
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
