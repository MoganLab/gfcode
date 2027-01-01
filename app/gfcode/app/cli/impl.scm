;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app cli impl)
  (import (scheme base)
    (scheme process-context)
    (liii string)
    (liii list)
    (liii error)
    (liii sys)
    (liii path)
    (liii pi code cli args)
    (gfcode app cli tui)
    (gfcode app cli prompt-history-dir)
    (gfcode app cli auth)
    (liii pi code config)
    (liii pi code config user-catalog)
    (liii pi code modes)
    (liii pi code modes flow)
    (liii pi code session-state)
    (liii pi code core prompt)
    (liii pi code core session-name)
    (liii pi code core session-manager)
    (gfcode app cli help)
    (gfcode app version)
    (liii pi ai models)
    (gfcode app interactive)
    (gfcode app interactive app-history)
    (gfcode app interactive resume)
    (gfcode app config app)
    (liii pi code core extensions types)
    (liii pi code core extensions registry)
    (liii pi code core extensions install)
    (liii pi code core skills)
    (liii pi code config settings)
    (liii pi ai log)
    (gfcode app cli startup-profile)
    (only (gfcode app interactive app-events) pi-app-add-status-message!)
  ) ;import
  (export main display-pi-help read-all-stdin run-goldpi run-pi
    resolve-interactive-session-file
  ) ;export
  (begin

    (define (read-all-stdin)
      (let loop
        ((acc '()))
        (let ((chunk (read-string 4096 (current-input-port))))
          (if (or (eof-object? chunk) (= (string-length chunk) 0))
            (let ((trimmed (string-trim-both (apply string-append (reverse acc)))))
              (if (string-null? trimmed) #f trimmed)
            ) ;let
            (loop (cons chunk acc))
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (strip-command-prefix args)
      (if (null? args)
        '()
        (let* ((rest (cdr args))
               (idx
                 (list-index (lambda (arg) (or (string=? arg "pi") (string-ends? arg "/gf")))
                   rest
                 ) ;list-index
               ) ;idx
              ) ;
          (if idx (drop rest (+ idx 1)) '())
        ) ;let*
      ) ;if
    ) ;define

    (define (%cli-color? tty-fn)
      (let ((force-color (get-environment-variable "FORCE_COLOR")))
        (cond
         ((and force-color (not (string=? force-color "0"))) #t)
         ((get-environment-variable "NO_COLOR") #f)
         (else (tty-fn))
        ) ;cond
      ) ;let
    ) ;define

    (define (%handle-list-models parsed)
      (let* ((config-dir (gf-get-config-dir))
             (cli-provider (pi-args-ref parsed 'provider))
             (target-provider
               (if
                 (and (string? cli-provider)
                   (not (string-null? (string-trim-both cli-provider)))
                 ) ;and
                 cli-provider
                 #f
               ) ;if
             ) ;target-provider
             (models-store (pi-build-config-catalog (path->string config-dir)))
             (search-arg (pi-args-ref parsed 'list-models))
             (search-pattern (if (string? search-arg) search-arg #f))
             (rows (pi-list-models models-store target-provider search-pattern))
             (use-color? (%cli-color? stdout-tty?))
             (table-text (pi-format-models-table rows search-pattern use-color?))
            ) ;
        (display table-text)
        0
      ) ;let*
    ) ;define

    (define (%validate-parsed-args reg parsed initial-msg rest-msgs)
      (let ((validators (extension-registry-validators reg)))
        (for-each
          (lambda (v)
            (catch #t
              (lambda () (v parsed initial-msg rest-msgs))
              (lambda (tag . info) (v parsed))
            ) ;catch
          ) ;lambda
          validators
        ) ;for-each
      ) ;let
    ) ;define

    (define (%has-matching-flow? reg parsed)
      (any (lambda (flow) ((extension-flow-def-predicate flow) parsed))
        (extension-registry-flows reg)
      ) ;any
    ) ;define

    (define (%resolved-cfg parsed)
      (pi-cfg-set (augment-pi-config (resolve-pi-config parsed (get-environment-variables))
                    parsed
                  ) ;augment-pi-config
        'gfcode-version
        (pi-version)
      ) ;pi-cfg-set
    ) ;define

    (define (%make-resolved-cfg parsed)
      (let ((cfg #f))
        (lambda () (if (not cfg) (set! cfg (%resolved-cfg parsed))) cfg)
      ) ;let
    ) ;define

    (define (%tui-session-name parsed resolve-cfg)
      (or (pi-args-ref parsed 'name)
        (and (or (pi-args-ref parsed 'continue) (pi-args-ref parsed 'session-file))
          (catch #t
            (lambda ()
              (resolve-initial-session-name parsed (resolve-cfg) (path->string (path-cwd)))
            ) ;lambda
            (lambda args #f)
          ) ;catch
        ) ;and
      ) ;or
    ) ;define

    (define (%tui-history-file parsed resolve-cfg)
      (let ((cwd (path->string (path-cwd))))
        (pi-resolve-history-file parsed (resolve-cfg) cwd)
      ) ;let
    ) ;define

    (define* (resolve-interactive-session-file parsed (resolve-cfg #f))
      (and (pi-args-ref parsed 'session-file)
        (let ((cwd (path->string (path-cwd))))
          (resolve-resume-session-file parsed
            (resolve-session-dir parsed ((or resolve-cfg (%make-resolved-cfg parsed))) cwd)
          ) ;resolve-resume-session-file
        ) ;let
      ) ;and
    ) ;define*

    (define (%make-resume-loader parsed resolve-cfg)
      (let ((cwd (path->string (path-cwd))))
        (lambda () (pi-load-resume-sessions parsed (resolve-cfg) cwd))
      ) ;let
    ) ;define

    (define (%select-resume-session parsed)
      (let-values (((current all) ((%make-resume-loader parsed (%make-resolved-cfg parsed)))))
        (pi-run-session-selector current all)
      ) ;let-values
    ) ;define

    (define (%run-interactive parsed initial-msg rest-msgs on-first-frame)
      (let* ((resolve-cfg (%make-resolved-cfg parsed))
             (info (pi-tui-footer-info parsed))
             (session-name (%tui-session-name parsed resolve-cfg))
             (no-skills? (pi-args-ref parsed 'no-skills #f))
             (skill-paths (pi-args-ref parsed 'skill-paths '()))
             (skills
               (pi-startup-phase "load-skills"
                 (lambda () (if no-skills? '() (pi-load-skills :skill-paths skill-paths)))
               ) ;pi-startup-phase
             ) ;skills
             (enable-skill-commands? (list-ref info 11))
             (app
               (pi-startup-phase "make-pi-app"
                 (lambda ()
                   (make-pi-app
                     :provider                  (car info)
                     :model                     (cadr info)
                     :thinking-level            (caddr info)
                     :supports-thinking         (cadddr info)
                     :available-thinking-levels (list-ref info 13)
                     :default-thinking-level    (list-ref info 4)
                     :model-thinking-levels     (list-ref info 9)
                     :on-save-thinking-level
                     (lambda (level) (pi-save-default-thinking-level! (list-ref info 5) level))
                     :session-name  session-name
                     :models        (list-ref info 6)
                     :default-model (list-ref info 7)
                     :session-file
                     (resolve-interactive-session-file parsed resolve-cfg)
                     :session-dir     (pi-prompt-history-session-dir parsed)
                     :resume-sessions (%make-resume-loader parsed resolve-cfg)
                     :no-session?     (pi-args-ref parsed 'no-session)
                     :hide-thinking   (list-ref info 8)
                     :on-save-hide-thinking
                     (lambda (hide) (pi-save-hide-thinking-block! (list-ref info 5) hide))
                     :context-window (list-ref info 10)
                     :on-save-model
                     (lambda (provider model-id)
                       (pi-save-default-model! (list-ref info 5) provider model-id)
                     ) ;lambda
                     :skills                skills
                     :enable-skill-commands enable-skill-commands?
                     :thinking-level-explicit
                     (if (> (length info) 12) (list-ref info 12) #f)
                   ) ;make-pi-app
                 ) ;lambda
               ) ;pi-startup-phase
             ) ;app
            ) ;
        (when (and (pi-args-ref parsed 'continue) (not (pi-args-ref parsed 'session-file)))
          (pi-startup-phase "rebuild-history"
            (lambda () (pi-app-rebuild-history! app (%tui-history-file parsed resolve-cfg)))
          ) ;pi-startup-phase
        ) ;when
        (pi-app-run app
          initial-msg
          rest-msgs
          :on-first-frame
          (and on-first-frame
            (lambda ()
              (let ((rows (on-first-frame)))
                (when rows
                  (for-each (lambda (line) (pi-app-add-status-message! app line)) rows)
                  (pi-app-render! app)
                ) ;when
              ) ;let
            ) ;lambda
          ) ;and
        ) ;pi-app-run
        0
      ) ;let*
    ) ;define

    (define (%run-pi-main parsed on-first-frame)
      (if (pi-args-ref parsed 'resume)
        (let ((selected (%select-resume-session parsed)))
          (if selected
            (%run-pi-main (pi-args-set (pi-args-set parsed 'resume #f) 'session-file selected)
              on-first-frame
            ) ;%run-pi-main
            0
          ) ;if
        ) ;let
        (let-values (((initial-msg rest-msgs)
                      (build-initial-prompt (and (not (stdin-tty?)) (read-all-stdin))
                        (process-file-arguments (pi-args-ref parsed 'file-args))
                        (pi-args-ref parsed 'messages)
                      ) ;build-initial-prompt
                     ) ;
                    ) ;
          (let ((reg (or (current-extension-registry) (default-extension-registry))))
            (%validate-parsed-args reg parsed initial-msg rest-msgs)
            (cond ((pi-args-ref parsed 'help) (display-pi-help) 0)
                  ((pi-args-ref parsed 'list-models) (%handle-list-models parsed))
                  ((and (pi-args-ref parsed 'provider)
                     (not (equal? (pi-args-ref parsed 'provider) "deepseek"))
                     (not (pi-args-ref parsed 'model))
                   ) ;and
                   (error 'pi-arg-error
                     (string-append "--provider requires --model (for example: --provider "
                       (pi-args-ref parsed 'provider)
                       " --model <pattern>)"
                     ) ;string-append
                   ) ;error
                  ) ;
                  ((and (string-null? initial-msg)
                     (null? rest-msgs)
                     (not (pi-args-ref parsed 'continue))
                     (not (pi-args-ref parsed 'compact))
                     (not (%has-matching-flow? reg parsed))
                   ) ;and
                   (begin
                     (if (and (stdin-tty?) (stdout-tty?))
                       (%run-interactive parsed "" '() on-first-frame)
                       (display-pi-help)
                     ) ;if
                     0
                   ) ;begin
                  ) ;
                  (else
                    (let ((mode (resolve-app-mode (pi-args-ref parsed 'mode)
                                  (pi-args-ref parsed 'print)
                                  (stdin-tty?)
                                  (stdout-tty?)
                                  (%has-matching-flow? reg parsed)
                                ) ;resolve-app-mode
                          ) ;mode
                         ) ;
                      (if (eq? mode 'interactive)
                        (%run-interactive parsed initial-msg rest-msgs on-first-frame)
                        (with-extension-registry reg
                          (lambda ()
                            (dispatch-pi-with-config parsed
                              (%resolved-cfg parsed)
                              mode
                              initial-msg
                              rest-msgs
                            ) ;dispatch-pi-with-config
                          ) ;lambda
                        ) ;with-extension-registry
                      ) ;if
                    ) ;let
                  ) ;else
            ) ;cond
          ) ;let
        ) ;let-values
      ) ;if
    ) ;define

    (define (%display-cli-error message)
      (let ((text (string-append "Error: " message)))
        (display-stderr (if (%cli-color? stderr-tty?) (string-append "\x1b;[31m" text "\x1b;[39m") text)
        ) ;display-stderr
      ) ;let
    ) ;define

    (define (%ensure-extensions-loaded!)
      (default-extension-registry)
    ) ;define

    (define (%parse-extension-subcmd-args args subcmd param-desc usage-syntax allow-force?)
      (let loop
        ((rem args) (local? #f) (force? #f) (target #f))
        (cond
         ((null? rem)
          (cond ((not target)
                 (display-stderr (string-append "Error: pi " subcmd " requires "
                                   param-desc "\nUsage: " usage-syntax "\n"
                                 ) ;string-append
                 ) ;display-stderr
                 #f
                ) ;
                (else (list local? force? target))
          ) ;cond
         ) ;
         ((or (string=? (car rem) "--local") (string=? (car rem) "-l"))
          (loop (cdr rem) #t force? target)
         ) ;
         ((and allow-force? (or (string=? (car rem) "--force") (string=? (car rem) "-f")))
          (loop (cdr rem) local? #t target)
         ) ;
         ((string-starts? (car rem) "-")
          (display-stderr (string-append "Error: unknown " subcmd " option: " (car rem) "\n")
          ) ;display-stderr
          #f
         ) ;
         ((not target) (loop (cdr rem) local? force? (car rem)))
         (else (display-stderr (string-append "Error: unexpected extra argument: " (car rem) "\n")
               ) ;display-stderr
           #f
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (%exec-subcmd parsed runner msg-prefix)
      (if (not parsed)
        1
        (begin
          (display (string-append msg-prefix (runner parsed) "\n"))
          0
        ) ;begin
      ) ;if
    ) ;define

    (define (%handle-install-command args)
      (%exec-subcmd (%parse-extension-subcmd-args args "install"
                      "a .scm file, package directory, or git url"
                      "gf pi install [--local|-l] [--force|-f] <file.scm | dir | url>"
                      #t
                    ) ;%parse-extension-subcmd-args
        (lambda (p) (pi-install-extension (caddr p) :local? (car p) :force? (cadr p)))
        "Installed extension to "
      ) ;%exec-subcmd
    ) ;define

    (define (%handle-uninstall-command args)
      (%exec-subcmd (%parse-extension-subcmd-args args "uninstall"
                      "an extension name" "gf pi uninstall [--local|-l] <name>"
                      #f
                    ) ;%parse-extension-subcmd-args
        (lambda (p) (pi-uninstall-extension (caddr p) :local? (car p)))
        "Uninstalled extension from "
      ) ;%exec-subcmd
    ) ;define

    (define (%handle-link-command args)
      (%exec-subcmd (%parse-extension-subcmd-args args "link"
                      "a local extension directory"
                      "gf pi link [--local|-l] <dir>" #f
                    ) ;%parse-extension-subcmd-args
        (lambda (p) (pi-link-extension (caddr p) :local? (car p)))
        "Linked extension to "
      ) ;%exec-subcmd
    ) ;define

    (define (%start-pi args)
      (with-pi-startup-report
        (lambda (report)
          (let ((finish (pi-startup-timer "time-to-first-frame")))
            (pi-startup-phase "load-extensions" %ensure-extensions-loaded!)
            (%run-pi-main (parse-pi-args args)
              (and finish (lambda () (finish) (and report (report))))
            ) ;%run-pi-main
          ) ;let
        ) ;lambda
      ) ;with-pi-startup-report
    ) ;define

    (define (%handle-config-command)
      (let ((result (pi-config-run (gf-get-config-dir))))
        (if (and (eq? result 'chat) (stdin-tty?) (stdout-tty?)) (%start-pi '()) 0)
      ) ;let
    ) ;define

    (define (run-pi raw-args)
      (catch #t
        (lambda ()
          (let ((stripped (strip-command-prefix raw-args)))
            (cond
             ((and (pair? stripped) (string=? (car stripped) "install"))
              (%handle-install-command (cdr stripped))
             ) ;
             ((and (pair? stripped) (string=? (car stripped) "uninstall"))
              (%handle-uninstall-command (cdr stripped))
             ) ;
             ((and (pair? stripped) (string=? (car stripped) "link"))
              (%handle-link-command (cdr stripped))
             ) ;
             ((and (pair? stripped) (string=? (car stripped) "config"))
              (%handle-config-command)
             ) ;
             ((and (pair? stripped) (string=? (car stripped) "auth"))
              (run-pi-auth (cdr stripped))
             ) ;
             ((and (pair? stripped) (string=? (car stripped) "login"))
              (run-pi-auth (cons "login" (cdr stripped)))
             ) ;
             (else (%start-pi stripped))
            ) ;cond
          ) ;let
        ) ;lambda
        (lambda (err-type . info)
          (let ((msg (pi-log-cli-error! err-type info)))
            (%display-cli-error msg)
            (when (pi-log-enabled?)
              (display-stderr (string-append "[WARN] error log: " (path->string (pi-log-file-path)) "\n")
              ) ;display-stderr
            ) ;when
            1
          ) ;let
        ) ;lambda
      ) ;catch
    ) ;define
    (define run-goldpi run-pi)

    (define (main)
      (exit (run-pi (command-line)))
    ) ;define
  ) ;begin
) ;define-library
