;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 编辑器输入变化：识别 bash 模式并联动边框颜色
(define-library (gfcode app interactive app-submit)
  (export %starts-with-char? %pi-app-editor-on-change pi-app-submit!
    pi-app-submit-initial! pi-parse-extension-command
    pi-find-app-extension-command pi-app-submit-extension-command!
    pi-app-try-plan-control! pi-app-try-review-control!
  ) ;export
  (import (scheme base)
    (liii string)
    (liii go)
    (liii tui)
    (liii pi agent queue)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive thinking)
    (gfcode app interactive bash)
    (gfcode app interactive app-completion)
    (gfcode app interactive app-model)
    (gfcode app interactive app-selection)
    (gfcode app interactive app-thinking)
    (gfcode app interactive app-session)
    (gfcode app interactive app-name)
    (gfcode app interactive app-resume)
    (gfcode app interactive app-config)
    (gfcode app interactive app-login)
    (gfcode app interactive app-exit)
    (gfcode app interactive app-plan-review)
    (gfcode app interactive app-todos)
    (gfcode app interactive app-view)
    (gfcode app interactive app-bash)
    (gfcode app interactive app-events)
    (gfcode app interactive review-control)
    (gfcode app interactive plan-control)
    (gfcode app interactive render)
    (gfcode app interactive plan-args)
    (gfcode app interactive working)
    (liii pi code core skills format)
    (liii pi code core extensions)
    (liii pi ai log)
  ) ;import
  (begin

    (define (%starts-with-char? s c)
      (and (> (string-length s) 0) (char=? (string-ref s 0) c))
    ) ;define

    (define (pi-parse-extension-command text)
      (if (not (%starts-with-char? text #\/))
        #f
        (let ((space (string-index text #\space)))
          (if space
            (cons (substring text 1 space)
              (string-trim (substring text (+ space 1) (string-length text)))
            ) ;cons
            (cons (substring text 1 (string-length text)) "")
          ) ;if
        ) ;let
      ) ;if
    ) ;define

    (define (pi-find-app-extension-command name)
      (or (find-extension-command (default-extension-registry) name)
        (find-extension-command (default-extension-registry) (string-append "/" name))
      ) ;or
    ) ;define

    (define (%pi-app-planning? app)
      (let ((entry (extension-ui-state-ref (%pi-app-extension-ui app) 'status "plan-mode"))
           ) ;
        (and entry (string? entry) (string-starts? (string-trim-both entry) "📝"))
      ) ;let
    ) ;define

    (define (%plan-control-send! chan message kind-label)
      (catch #t
        (lambda ()
          (let ((ok (chan-try-send! chan message)))
            (or ok
              (begin
                (pi-log-error! (string-append "plan-control " kind-label " not sent: channel full (timeout)")
                ) ;pi-log-error!
                #f
              ) ;begin
            ) ;or
          ) ;let
        ) ;lambda
        (lambda (tag . err)
          (pi-log-error! (string-append "plan-control " kind-label " not sent: " (symbol->string tag))
          ) ;pi-log-error!
          #f
        ) ;lambda
      ) ;catch
    ) ;define

    (define (%plan-quit-control! app chan)
      (if (%plan-control-send! chan '(quit) "quit")
        (pi-app-flash! app "Quitting plan mode after the current generation.")
        (pi-app-flash! app
          "Plan control (quit) could not be delivered; the channel may be closed."
        ) ;pi-app-flash!
      ) ;if
      (editor-set-text! (pi-app-editor app) "")
    ) ;define

    (define (%plan-switch-control! app chan auto?)
      (let ((ok (%plan-control-send! chan (cons 'switch auto?) "switch")))
        (if (not ok)
          (pi-app-flash! app
            "Plan control (switch) could not be delivered; the channel may be closed."
          ) ;pi-app-flash!
          (begin
            (pi-app-plan-control-switch! app auto?)
            (pi-app-flash! app
              (if auto?
                "Switching to autoplan after the current generation."
                "Switching to plan after the current generation."
              ) ;if
            ) ;pi-app-flash!
          ) ;begin
        ) ;if
      ) ;let
      (editor-set-text! (pi-app-editor app) "")
    ) ;define

    (define (%plan-do-busy! app)
      (pi-app-flash! app
        "Wait for the current generation to finish before using /plan --do."
      ) ;pi-app-flash!
      (editor-set-text! (pi-app-editor app) "")
    ) ;define

    (define (pi-app-try-plan-control! app command args)
      (let ((name (extension-command-def-name command)))
        (and (or (equal? name "plan") (equal? name "/plan"))
          (%pi-app-planning? app)
          (pi-queue-busy? (pi-app-queue app))
          (let-values (((quit? auto? do? error) (parse-plan-command-args (if (string? args) args "")))
                      ) ;
            (let ((chan (pi-app-plan-control-chan app)))
              (cond ((plan-command-arg-error? error)
                     (pi-app-flash! app error)
                     (pi-app-render! app)
                     #t
                    ) ;
                    (do? (%plan-do-busy! app) (pi-app-render! app) #t)
                    ((or quit? chan)
                     (cond (quit? (%plan-quit-control! app chan))
                           (else (%plan-switch-control! app chan auto?))
                     ) ;cond
                     (pi-app-render! app)
                     #t
                    ) ;
                    (else #f)
              ) ;cond
            ) ;let
          ) ;let-values
        ) ;and
      ) ;let
    ) ;define

    (define (pi-app-try-review-control! app command args)
      (let ((name (extension-command-def-name command)))
        (and (or (equal? name "review") (equal? name "/review"))
          (%pi-app-review-active? app)
          (pi-queue-busy? (pi-app-queue app))
          (let* ((trim (string-trim (if (string? args) args "")))
                 (auto? (equal? trim "--auto"))
                 (plain? (or (string-null? trim) auto?))
                 (chan (pi-app-review-control-chan app))
                ) ;
            (and chan
              plain?
              (if (%plan-control-send! chan (cons 'switch auto?) "review-control")
                (begin
                  (pi-app-review-control-switch! app auto?)
                  (pi-app-flash! app
                    (if auto? "Switched to auto review." "Switched to manual review.")
                  ) ;pi-app-flash!
                  (editor-set-text! (pi-app-editor app) "")
                  (pi-app-render! app)
                  #t
                ) ;begin
                (begin
                  (pi-app-flash! app
                    "Review mode switch could not be delivered; the channel may be closed."
                  ) ;pi-app-flash!
                  #t
                ) ;begin
              ) ;if
            ) ;and
          ) ;let*
        ) ;and
      ) ;let
    ) ;define

    (define (%send-extension-job! app job)
      (catch #t
        (lambda ()
          (chan-try-recv! (pi-app-abort-chan app) #f)
          (when (eq? (car job) 'extension_command)
            (pi-app-publish-request-selection! app)
          ) ;when
          (chan-send! (pi-app-jobs-chan app) job 1000)
        ) ;lambda
        (lambda (tag . err) #f)
      ) ;catch
    ) ;define

    (define (%submit-command! app label job)
      (let ((saved-text (editor-text (pi-app-editor app)))
            (ok? (if (pi-queue-idle? (pi-app-queue app))
                   (begin
                     (pi-app-add-user-message! app label)
                     (%send-extension-job! app job)
                   ) ;begin
                   #f
                 ) ;if
            ) ;ok?
           ) ;
        (pi-app-render! app)
        (if ok?
          (begin
            (editor-set-text! (pi-app-editor app) "")
            (pi-queue-set-busy! (pi-app-queue app))
            (working-reset! (pi-app-working app))
            #t
          ) ;begin
          (begin
            (if (pi-queue-idle? (pi-app-queue app))
              (begin
                (editor-set-text! (pi-app-editor app) saved-text)
                (pi-app-flash! app "Failed to start command.")
              ) ;begin
              (begin
                (editor-set-text! (pi-app-editor app) "")
                (pi-app-flash! app "Wait for the current task before running a command.")
              ) ;begin
            ) ;if
            #f
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

    (define (pi-app-submit-extension-command! app command args)
      (let* ((name (extension-command-def-name command))
             (label (string-append (if (string-starts? name "/") "" "/")
                      name
                      (if (string-null? args) "" (string-append " " args))
                    ) ;string-append
             ) ;label
             (job (list 'extension_command
                    name
                    args
                    (list (pi-app-provider app) (pi-app-model app))
                  ) ;list
             ) ;job
             (cmd-sent (%submit-command! app label job))
            ) ;
        (when (and cmd-sent (or (equal? name "review") (equal? name "/review")))
          (%pi-app-review-active?-set! app #t)
        ) ;when
        #t
      ) ;let*
    ) ;define

    (define (pi-app-submit-initial! app initial-msg rest-msgs)
      (unless (string-null? initial-msg)
        (pi-app-submit! app initial-msg)
      ) ;unless
      (for-each (lambda (msg) (pi-app-submit! app msg)) rest-msgs)
    ) ;define

    (define (%pi-app-editor-on-change app ed text)
      (let ((bash? (%starts-with-char? (string-trim-left text) #\!)))
        (completion-update! app ed 'natural)
        (%pi-app-bash-mode?-set! app bash?)
        (editor-set-border-color! ed
          (if bash?
            pi-bash-border-color
            (pi-thinking-border-color (pi-app-thinking-level app))
          ) ;if
        ) ;editor-set-border-color!
      ) ;let
    ) ;define

    (define* (pi-app-submit! app text (mode 'auto))
      (let* ((clean-text (string-trim text))
             (clean (if (and (pi-app-enable-skill-commands? app) (string-starts? clean-text "/skill:"))
                      (expand-skill-command clean-text (pi-app-skills app))
                      clean-text
                    ) ;if
             ) ;clean
            ) ;
        (unless (string-null? clean)
          (cond ((pi-app-model-command? clean) (pi-app-submit-model! app clean))
                ((pi-app-thinking-command? clean) (pi-app-submit-thinking! app clean))
                ((string=? clean "/compact") (%submit-command! app clean '(compact)))
                ((pi-app-session-command? clean) (pi-app-submit-session! app))
                ((pi-app-name-command? clean) (pi-app-submit-name! app clean))
                ((pi-app-resume-command? clean) (pi-app-submit-resume! app clean))
                ((pi-app-config-command? clean) (pi-app-submit-config! app))
                ((pi-app-login-command? clean) (pi-app-submit-login! app clean))
                ((pi-app-exit-command? clean) (pi-app-submit-exit! app))
                ((pi-app-view-command? clean) (pi-app-submit-view! app clean) #t)
                ((and (equal? clean "/todos") (pi-app-try-todos! app "/todos" "")) #t)
                ((and (%starts-with-char? clean #\/)
                   (let* ((parsed-command (pi-parse-extension-command clean))
                          (command (and parsed-command (pi-find-app-extension-command (car parsed-command)))
                          ) ;command
                         ) ;
                     (and command
                       (or (pi-app-try-todos! app command (cdr parsed-command))
                         (pi-app-try-plan-review! app command (cdr parsed-command))
                         (pi-app-try-plan-control! app command (cdr parsed-command))
                         (pi-app-try-review-control! app command (cdr parsed-command))
                         (pi-app-submit-extension-command! app command (cdr parsed-command))
                       ) ;or
                     ) ;and
                   ) ;let*
                 ) ;and
                 #t
                ) ;
                (else
                  (let* ((bang? (%starts-with-char? clean #\!))
                         (excluded? (and bang? (> (string-length clean) 1) (char=? (string-ref clean 1) #\!))
                         ) ;excluded?
                         (cmd-start (if excluded? 2 1))
                         (command
                           (and bang?
                             (not (string-null? (string-trim (substring clean cmd-start))))
                             (string-trim (substring clean cmd-start))
                           ) ;and
                         ) ;command
                        ) ;
                    (if command
                      (pi-app-run-bash! app command :excluded? excluded?)
                      (let ((q (pi-app-queue app)) (ed (pi-app-editor app)))
                        (cond ((pi-queue-busy? q)
                               (if (eq? mode 'follow-up)
                                 (pi-app-queue-follow-up! app clean)
                                 (pi-app-queue-steering! app clean)
                               ) ;if
                               (editor-set-text! ed "")
                               (pi-app-scroll-bottom! app)
                               (pi-app-render! app)
                              ) ;
                              (else (pi-queue-enqueue! q clean)
                                (editor-set-text! ed "")
                                (pi-app-scroll-bottom! app)
                                (pi-app-drain-queue! app)
                              ) ;else
                        ) ;cond
                      ) ;let
                    ) ;if
                  ) ;let*
                ) ;else
          ) ;cond
        ) ;unless
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
