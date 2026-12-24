;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code modes flow)
  (import (scheme base)
    (scheme process-context)
    (scheme write)
    (liii uuid)
    (liii pi ai time)
    (liii string)
    (liii list)
    (only (liii os) putenv)
    (liii path)
    (liii pi code cli args)
    (liii pi code config)
    (liii pi code session-state)
    (liii pi code core prompt)
    (liii pi code core session-manager)
    (liii pi code core session-name)
    (liii pi agent loop)
    (liii pi agent tools)
    (liii pi ai abort)
    (liii pi ai dispatch)
    (liii pi ai message)
    (liii pi ai types)
    (liii pi code event)
    (liii pi code core compaction session)
    (liii pi code core compaction flow)
    (liii pi code core session-projection)
    (liii pi code modes output)
    (liii pi code modes verbose)
    (liii pi code core extensions runtime)
    (liii pi code core session-entry)
    (liii pi code core extensions types)
    (liii pi code core extensions registry)
    (liii pi code core skills)
    (liii pi code all-in-one request)
  ) ;import
  (export prepare-system-prompt persist-initial-user-msg!
    run-agent-loop-with-timeout emit-json-event run-session-flow
    run-compact-flow %persist-runtime!
  ) ;export
  (begin

    (define (%collect-custom-tool-info reg)
      (if (not (extension-registry? reg))
        '()
        (map
          (lambda (t)
            (list (extension-tool-def-name t)
              (cons 'snippet (extension-tool-def-snippet t))
              (cons 'guidelines (extension-tool-def-guidelines t))
            ) ;list
          ) ;lambda
          (extension-registry-tools-list reg)
        ) ;map
      ) ;if
    ) ;define

    (define (%resolve-session-timeout parsed cfg)
      (let ((st (pi-args-ref parsed 'session-timeout)))
        (if (number? st) st (pi-cfg-ref cfg 'session-timeout 0))
      ) ;let
    ) ;define

    (define* (prepare-system-prompt cfg parsed (skills #f))
      (let* ((cwd (path->string (path-cwd)))
             (sys-override (and (pi-args-ref parsed 'system-prompt)
                             (pi-resolve-prompt-input (pi-args-ref parsed 'system-prompt))
                           ) ;and
             ) ;sys-override
             (appends (map pi-resolve-prompt-input
                        (or (pi-args-ref parsed 'append-system-prompt) '())
                      ) ;map
             ) ;appends
             (reg (or (pi-cfg-ref cfg 'registry)
                    (current-extension-registry)
                    (default-extension-registry)
                  ) ;or
             ) ;reg
             (custom-info (%collect-custom-tool-info reg))
             (max-turns (or (pi-args-ref parsed 'max-turns) (pi-cfg-ref cfg 'max-turns 0)))
             (session-timeout (%resolve-session-timeout parsed cfg))
             (skills
               (or skills
                 (if (pi-args-ref parsed 'no-skills #f)
                   '()
                   (pi-load-skills :skill-paths (pi-args-ref parsed 'skill-paths '()))
                 ) ;if
               ) ;or
             ) ;skills
            ) ;
        (pi-build-system-prompt (pi-cfg-ref cfg 'tools)
          cwd
          (pi-load-project-context cwd)
          sys-override
          appends
          custom-info
          session-timeout
          max-turns
          :skills   skills
          :add-dirs (pi-args-ref parsed 'add-dirs '())
        ) ;pi-build-system-prompt
      ) ;let*
    ) ;define*

    (define* (%system-prompt-for cfg parsed (skills #f))
      (let* ((base (prepare-system-prompt cfg parsed skills))
             (reg (or (pi-cfg-ref cfg 'registry)
                    (current-extension-registry)
                    (default-extension-registry)
                  ) ;or
             ) ;reg
            ) ;
        (lambda (tool-calls)
          (let ((injections (extension-registry-collect-prompt-injectors reg tool-calls)))
            (if (null? injections) base (string-join (cons base injections) "\n\n"))
          ) ;let
        ) ;lambda
      ) ;let*
    ) ;define*

    (define (persist-initial-user-msg! parsed sdir sfile init-msgs)
      (let ((old-history
              (if sdir
                (let ((source (resolve-resume-session-file parsed sdir)))
                  (if source (read-session-history source) '())
                ) ;let
                '()
              ) ;if
            ) ;old-history
           ) ;
        (persist-new-messages! sfile old-history init-msgs)
      ) ;let
    ) ;define

    (define (%make-request-dispatcher emit probe-fn request-fn)
      (lambda (provider config messages system-prompt tools on-event timeout)
        (if (equal? (pi-cfg-ref config 'provider) "all-in-one")
          (pi-all-in-one-request-stream provider
            (pi-cfg-set config 'emit emit)
            messages
            system-prompt
            tools
            on-event
            timeout
            probe-fn
            request-fn
          ) ;pi-all-in-one-request-stream
          (if request-fn
            (request-fn provider config messages system-prompt tools on-event timeout)
            (pi-request-provider-stream provider config messages system-prompt
              tools on-event timeout
            ) ;pi-request-provider-stream
          ) ;if
        ) ;if
      ) ;lambda
    ) ;define

    (define* (run-agent-loop-with-timeout cfg
               init-msgs
               system-prompt
               emit
               parsed
               (compaction #f)
               (emit-initial? #t)
               (probe-fn #f)
               (request-fn #f)
             ) ;run-agent-loop-with-timeout
      (let* ((timeout (pi-resolve-timeout parsed cfg))
             (max-turns (or (pi-args-ref parsed 'max-turns) (pi-cfg-ref cfg 'max-turns 0)))
             (session-timeout (%resolve-session-timeout parsed cfg))
            ) ;
        (run-agent-loop cfg
          init-msgs
          system-prompt
          emit
          timeout
          max-turns
          session-timeout
          compaction
          (%make-request-dispatcher emit probe-fn request-fn)
          emit-initial?
        ) ;run-agent-loop
      ) ;let*
    ) ;define*

    (define (emit-json-event ev-type . args)
      (let ((ev (pi-build-json-event ev-type args)))
        (when ev
          (display (pi-serialize-event ev))
          (newline)
        ) ;when
      ) ;let
    ) ;define

    (define* (%project-restore-context sfile (cfg '()))
      (let* ((pending ((pi-cfg-ref cfg 'extension-pending-ids (lambda () '()))))
             (leaf
              ((pi-cfg-ref cfg 'extension-leaf (lambda () (pi-cfg-ref cfg 'active-leaf))))
             ) ;leaf
             (entries (pi-read-session-entries sfile))
            ) ;
        (define (mask entry)
          (if
            (member (cdr (or (assoc "id" entry) '(id . #f))) pending)
            (cons '("type" . "custom") (remove (lambda (p) (equal? (car p) "type")) entry))
            entry
          ) ;if
        ) ;define
        (let-values (((msgs state diag)
                      (pi-build-session-projection (if (null? pending) entries (map mask entries))
                        leaf
                      ) ;pi-build-session-projection
                     ) ;
                    ) ;
          (%warn-projection-diagnostics diag)
          (values msgs state)
        ) ;let-values
      ) ;let*
    ) ;define*

    (define (%warn-projection-diagnostics diag)
      (for-each
        (lambda (p)
          (let ((reason (cdr p)))
            (cond
             ((string? reason)
              (display-stderr (string-append "projection warning: " (symbol->string (car p)) ": " reason)
              ) ;display-stderr
             ) ;
             ((pair? reason)
              (display-stderr (string-append "projection warning: "
                                (symbol->string (car p))
                                ": skipped "
                                (number->string (length reason))
                                " unknown-type entries"
                              ) ;string-append
              ) ;display-stderr
             ) ;
             (else #f)
            ) ;cond
          ) ;let
        ) ;lambda
        (or diag '())
      ) ;for-each
    ) ;define

    (define (%persist-runtime! cfg messages)
      (let ((saved? (pi-cfg-ref cfg 'extension-saved? #f))
            (write (pi-cfg-ref cfg 'extension-write #f))
           ) ;
        (if (procedure? write)
          (for-each
            (lambda (msg)
              (unless (and (procedure? saved?) (saved? msg))
                (write (lambda (id parent ts) (pi-session-message-entry id parent ts msg)))
              ) ;unless
            ) ;lambda
            messages
          ) ;for-each
          (persist-new-messages! (pi-cfg-ref cfg 'extension-file #f) '() messages 0)
        ) ;if
      ) ;let
    ) ;define

    (define (%msg-stop-reason msg)
      (cond ((pi-assistant-message? msg) (pi-assistant-message-stop-reason msg))
            ((pi-message? msg) #f)
            ((list? msg) (pi-agent-assoc-val 'stopReason "stopReason" msg #f))
            (else #f)
      ) ;cond
    ) ;define

    (define (%turn-aborted? msgs)
      (let ((sr
              (let loop
                ((rest (reverse msgs)))
                (cond ((null? rest) #f)
                      ((or (pi-assistant-message? (car rest))
                         (and (list? (car rest))
                           (equal? (pi-agent-assoc-val 'role "role" (car rest) #f) "assistant")
                         ) ;and
                       ) ;or
                       (%msg-stop-reason (car rest))
                      ) ;
                      (else (loop (cdr rest)))
                ) ;cond
              ) ;let
            ) ;sr
           ) ;
        (or (and (string? sr) (string=? sr "aborted"))
          (and (pi-aborted?) (string? sr) (string=? sr "toolUse"))
        ) ;or
      ) ;let
    ) ;define

    (define (%settle-turn! cfg res-msgs persisted-count aborted?)
      (let ((emit (pi-cfg-ref cfg 'emit-extension-event))
            (set-guard (pi-cfg-ref cfg 'extension-before-write-set!))
            (flushed? #f)
           ) ;
        (define (flush!)
          (unless flushed?
            (set! flushed? #t)
            (%persist-runtime! cfg (drop res-msgs persisted-count))
          ) ;unless
        ) ;define
        (define (emit-agent-end!)
          (when (procedure? emit)
            (emit 'agent_end (list (cons 'messages res-msgs)))
          ) ;when
        ) ;define
        (if (and aborted? (procedure? set-guard))
          (begin
            (set-guard flush!)
            (dynamic-wind (lambda () #t)
              emit-agent-end!
              (lambda () (set-guard #f) (flush!))
            ) ;dynamic-wind
          ) ;begin
          (begin
            (flush!)
            (emit-agent-end!)
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

    (define (%with-request-model cfg parsed)
      (let ((prepare (pi-cfg-ref cfg 'prepare-request))
            (apply-model (pi-cfg-ref cfg 'extension-apply-chain))
           ) ;
        (pi-cfg-set cfg
          'prepare-request
          (lambda (base)
            (apply-model (if (procedure? prepare) (prepare base) base) parsed)
          ) ;lambda
        ) ;pi-cfg-set
      ) ;let
    ) ;define

    (define (%session-context parsed sfile sdir session-file-override cfg)
      (if
        (and sfile
          (or session-file-override (and sdir (resolve-resume-session-file parsed sdir)))
        ) ;and
        (%project-restore-context sfile cfg)
        (values '() #f)
      ) ;if
    ) ;define

    (define* (run-session-flow parsed
               cfg
               initial-msg
               emit
               on-finish
               (session-file #f)
               (rest-msgs '())
               (emit-initial? #t)
             ) ;run-session-flow
      (let*-values (((skills)
                     (if (pi-args-ref parsed 'no-skills #f)
                       '()
                       (pi-load-skills :skill-paths (pi-args-ref parsed 'skill-paths '()))
                     ) ;if
                    ) ;
                    ((cwd) (path->string (path-cwd)))
                    ((sfile sdir)
                     (if session-file
                       (begin
                         (unless (path-exists? session-file)
                           (save-session-header! session-file (uuid4) (pi-iso-8601-utc-now) cwd)
                         ) ;unless
                         (values session-file #f)
                       ) ;begin
                       (setup-session-file-with-name parsed cfg cwd)
                     ) ;if
                    ) ;
                    ((cfg)
                     (pi-cfg-set cfg
                       'session-id
                       (if sfile (read-session-id sfile) (or (pi-cfg-ref cfg 'session-id) (uuid7)))
                     ) ;pi-cfg-set
                    ) ;
                    ((context session-state) (%session-context parsed sfile sdir session-file cfg))
                    ((cfg warnings) (pi-resolve-session-state cfg session-state parsed))
                    ((cfg) (bind-extension-runtime cfg sfile (pi-args-ref parsed 'add-dirs '())))
                    ((cfg) (%with-request-model cfg parsed))
                   ) ;
        (let* ((jobs-root (path->string (path-join (pi-get-agent-dir) "jobs")))
               (job-file
                 (path->string
                   (if sfile
                     (path-join jobs-root (path-stem (path sfile)) "jobs.json")
                     (path-join jobs-root "jobs.json")
                   ) ;if
                 ) ;path->string
               ) ;job-file
              ) ;
          (putenv "GF_SESSION_JOBS_FILE" job-file)
        ) ;let*
        (define run-cfg (pi-cfg-set cfg 'defer-agent-end? #t))
        (for-each display-stderr warnings)
        (let ((prompts (append (if (string-null? initial-msg) '() (list initial-msg)) rest-msgs)
              ) ;prompts
             ) ;
          (when emit
            (emit 'session cwd)
          ) ;when
          (let ((state (vector context (length context)))
                (timeout (pi-resolve-timeout parsed cfg))
               ) ;
            (let loop
              ((remaining prompts) (current-msgs context) (follow? #f))
              (let* ((queued ((pi-cfg-ref cfg 'take-extension-initial) (and (not follow?) (pair? remaining)))
                     ) ;queued
                     (current-msgs (append current-msgs queued))
                     (next-msgs
                       (if (and (not follow?) (pair? remaining))
                         (append current-msgs (list (pi-user-message (car remaining))))
                         current-msgs
                       ) ;if
                     ) ;next-msgs
                    ) ;
                (when (pair? remaining)
                  (%persist-runtime! cfg (drop next-msgs (length current-msgs)))
                ) ;when
                (vector-set! state 0 next-msgs)
                (vector-set! state 1 (length next-msgs))
                (let* ((compaction (pi-make-compaction-option parsed cfg sfile state timeout emit))
                       (agent-msgs (run-agent-loop-with-timeout run-cfg
                                     next-msgs
                                     (%system-prompt-for cfg parsed skills)
                                     emit
                                     parsed
                                     compaction
                                     emit-initial?
                                     #f
                                     (pi-cfg-ref cfg 'request-fn)
                                   ) ;run-agent-loop-with-timeout
                       ) ;agent-msgs
                       (aborted? (%turn-aborted? agent-msgs))
                       (res-msgs (if aborted? agent-msgs (pi-maybe-compact compaction agent-msgs)))
                      ) ;
                  (%settle-turn! cfg res-msgs (vector-ref state 1) aborted?)
                  (let ((rest (if (and (not follow?) (pair? remaining)) (cdr remaining) remaining)))
                    (cond (((pi-cfg-ref cfg 'extension-trigger-pending?)) (loop rest res-msgs #t))
                          ((pair? rest) (loop rest res-msgs #f))
                          (else (on-finish res-msgs))
                    ) ;cond
                  ) ;let
                ) ;let*
              ) ;let*
            ) ;let
          ) ;let
        ) ;let
      ) ;let*-values
    ) ;define*

    (define* (run-compact-flow parsed cfg initial-msg emit (emit-initial? #t))
      (let* ((cwd (path->string (path-cwd)))
             (config-dir (pi-cfg-config-dir cfg))
             (sdir (resolve-session-dir parsed cfg cwd))
             (sfile (find-latest-session-file sdir))
             (has-prompt? (not (string-null? initial-msg)))
            ) ;
        (if (not sfile)
          (error 'compact-error (string-append "No session found to compact under " sdir))
          (let* ((settings (pi-load-compaction-settings config-dir))
                 (timeout (pi-resolve-timeout parsed cfg))
                 (result (pi-compact-session! cfg sfile settings timeout "manual"))
                 (line (pi-format-compaction-summary result "Compacted"))
                ) ;
            (display-stderr line)
            (if (not has-prompt?)
              (begin
                (display line)
                (newline)
                0
              ) ;begin
              (let* ((projection
                       (let-values (((p _st) (%project-restore-context sfile)))
                         p
                       ) ;let-values
                     ) ;projection
                     (init-msgs (append projection (list (pi-user-message initial-msg))))
                     (state (vector init-msgs (length init-msgs)))
                    ) ;
                (persist-new-messages! sfile projection init-msgs (length projection))
                (when emit
                  (emit 'session cwd)
                ) ;when
                (let* ((compaction (pi-make-compaction-option parsed cfg sfile state timeout emit))
                       (res-msgs (run-agent-loop-with-timeout cfg
                                   init-msgs
                                   (%system-prompt-for cfg parsed)
                                   emit
                                   parsed
                                   compaction
                                   emit-initial?
                                 ) ;run-agent-loop-with-timeout
                       ) ;res-msgs
                      ) ;
                  (persist-new-messages! sfile (vector-ref state 0) res-msgs (vector-ref state 1))
                  (if (procedure? emit)
                    (handle-verbose-result (and (pair? res-msgs) (car (reverse res-msgs))))
                    (handle-print-result (and (pair? res-msgs) (car (reverse res-msgs))))
                  ) ;if
                ) ;let*
              ) ;let*
            ) ;if
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
