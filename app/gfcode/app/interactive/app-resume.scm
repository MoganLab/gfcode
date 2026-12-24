;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; /resume 命令：在运行中的 TUI 内复用 --resume 的会话选择器切换会话。
;; 前台：边界拒绝（忙碌、--no-session、无数据源）后以 active-selector
;; 打开 make-session-selector；确认后向 jobs-chan 投递 session_resume 任务，
;; 由后台 worker 串行切换 sfile-box，完成后经 event-chan 回填名称与提示。
(define-library (gfcode app interactive app-resume)
  (export pi-app-resume-command?
    pi-app-submit-resume!
    pi-app-handle-resume-event!
  ) ;export
  (import (scheme base)
    (scheme file)
    (liii go)
    (liii string)
    (liii list)
    (liii tui)
    (liii pi agent queue)
    (liii pi code core session-stats)
    (liii pi code core context-usage)
    (gfcode app interactive state)
    (gfcode app interactive app-todos)
    (gfcode app interactive render)
    (gfcode app interactive views)
    (gfcode app interactive app-history)
    (gfcode app interactive footer)
    (gfcode app interactive thinking)
    (gfcode app interactive app-model)
    (gfcode app interactive app-thinking)
    (gfcode app interactive app-selection)
    (gfcode app interactive app-bash)
    (gfcode app interactive session-selector)
  ) ;import
  (begin

    (define (pi-app-resume-command? text)
      (or (string=? text "/resume") (string-starts? text "/resume "))
    ) ;define

    (define (%refuse! app text)
      (editor-set-text! (pi-app-editor app) "")
      (container-add! (%pi-app-chat app) (make-tool-card "resume" '() 'error text))
      (pi-app-render! app)
    ) ;define

    (define %busy-message "Agent is busy; try /resume again later")

    (define (%show-resume-selector! app)
      (catch #t
        (lambda ()
          (let-values (((current all) ((pi-app-resume-sessions app))))
            (editor-set-text! (pi-app-editor app) "")
            (editor-set-focused! (pi-app-editor app) #f)
            (%pi-app-active-selector-set! app
              (make-session-selector current
                all
                (lambda (path) (%confirm-resume! app path))
                (lambda () (pi-app-close-selector! app))
                :incremental #t
              ) ;make-session-selector
            ) ;%pi-app-active-selector-set!
            (pi-app-render! app)
          ) ;let-values
        ) ;lambda
        (lambda (tag . args) (%refuse! app "Failed to load resume sessions"))
      ) ;catch
    ) ;define

    (define (%confirm-resume! app path)
      (%pi-app-active-selector-set! app #f)
      (editor-set-focused! (pi-app-editor app) #t)
      (if (%busy? app)
        (%refuse! app %busy-message)
        (let ((sent?
                (catch #t
                  (lambda () (chan-send! (pi-app-jobs-chan app) (list 'session_resume path) 1000))
                  (lambda (tag . args) #f)
                ) ;catch
              ) ;sent?
             ) ;
          (unless sent?
            (container-add! (%pi-app-chat app)
              (make-tool-card "resume" '() 'error "Failed to resume session")
            ) ;container-add!
          ) ;unless
        ) ;let
      ) ;if
      (pi-app-render! app)
    ) ;define

    (define (%busy? app)
      (let ((q (pi-app-queue app)))
        (or (pi-queue-busy? q) (not (pi-queue-empty? q)) (pi-app-bash-running? app))
      ) ;let
    ) ;define

    (define (pi-app-submit-resume! app text)
      (cond
       ((not (string=? (string-trim-both text) "/resume"))
        (%refuse! app "Usage: /resume")
       ) ;
       ((%busy? app) (%refuse! app %busy-message))
       ((pi-app-no-session? app)
        (%refuse! app "Session persistence is disabled (--no-session)")
       ) ;
       ((not (procedure? (pi-app-resume-sessions app)))
        (%refuse! app "Session listing is unavailable")
       ) ;
       (else (%show-resume-selector! app))
      ) ;cond
    ) ;define

    (define (%resume-ref alist key)
      (cdr (or (assoc key alist) (cons #f #f)))
    ) ;define

    (define (%resume-find-model app provider model-id)
      (find
        (lambda (model)
          (and (equal? (%resume-ref model 'provider) provider)
            (equal? (%resume-ref model 'id) model-id)
          ) ;and
        ) ;lambda
        (or (pi-app-models app) '())
      ) ;find
    ) ;define

    (define (%apply-resume-thinking! app state)
      (let* ((level (%resume-ref state 'thinkingLevel))
             (valid? (and (string? level) (member level (pi-app-available-thinking-levels app)))
             ) ;valid?
            ) ;
        (cond ((not (string? level)) #f)
              ((not valid?)
               (%pi-app-thinking-level-explicit?-set! app #f)
               (string-append "thinking level \""
                 level
                 "\" unsupported by this model; keeping \""
                 (or (pi-app-thinking-level app) "unset")
                 "\""
               ) ;string-append
              ) ;
              ((not (pi-app-supports-thinking? app))
               (pi-app-apply-thinking-level-ui! app "off")
               (%pi-app-thinking-level-explicit?-set! app #f)
               (string-append "thinking level \"" level "\" unsupported; using \"off\"")
              ) ;
              (else (%pi-app-thinking-level-explicit?-set! app #t)
                (pi-app-apply-thinking-level-ui! app level)
                #f
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define

    (define (%resume-assistant-node? app state)
      (let ((intent (%resume-ref state 'modelIntent)))
        (and (equal? (%resume-ref state 'modelSource) "assistant")
          (equal? (pi-app-provider app) "all-in-one")
          (or (not (pair? intent)) (equal? (%resume-ref intent 'provider) "all-in-one"))
        ) ;and
      ) ;let
    ) ;define

    (define (%apply-resume-state! app state)
      (if (not (pair? state))
        (values #t #f #f)
        (let* ((state-model (%resume-ref state 'model))
               (provider (and (pair? state-model) (%resume-ref state-model 'provider)))
               (model-id (and (pair? state-model)
                           (or (%resume-ref state-model 'modelId) (%resume-ref state-model 'model-id))
                         ) ;and
               ) ;model-id
              ) ;
          (if (not (and (string? provider) (string? model-id)))
            (values #t #f #f)
            (if (%resume-assistant-node? app state)
              (values #t
                #f
                (string-append (pi-app-provider app) "/" (or (pi-app-model app) ""))
              ) ;values
              (let ((model (%resume-find-model app provider model-id)))
                (if (not model)
                  (values #f
                    (string-append "model " provider "/" model-id
                      " is unavailable; keeping current model"
                    ) ;string-append
                    #f
                  ) ;values
                  (begin
                    (pi-app-apply-model-ui! app model)
                    (values #t
                      (%apply-resume-thinking! app state)
                      (string-append provider "/" model-id)
                    ) ;values
                  ) ;begin
                ) ;if
              ) ;let
            ) ;if
          ) ;if
        ) ;let*
      ) ;if
    ) ;define

    (define (pi-app-handle-resume-event! app ev)
      (case (car ev)
            ((session_resumed)
             (let* ((path (cadr ev))
                    (name (and (> (length ev) 2) (caddr ev)))
                    (state (and (> (length ev) 3) (list-ref ev 3)))
                    (base (if name
                            (string-append "Resumed session: " name)
                            (string-append "Resumed session: " path)
                          ) ;if
                    ) ;base
                   ) ;
               ((%pi-app-completion-jobs app) 'cancel)
               (%pi-app-completion-set! app #f)
               (pi-app-clear-todos-snapshot! app)
               (when (and (string? path) (file-exists? path))
                 (unless (pi-app-rebuild-history! app path)
                   (container-add! (%pi-app-chat app)
                     (make-tool-card "resume" '() 'error "Failed to rebuild session history")
                   ) ;container-add!
                 ) ;unless
               ) ;when
               (%pi-app-session-name-set! app name)
               (pi-footer-set-model-override! (%pi-app-footer app) #f #f #f)
               (pi-footer-set-session-name! (%pi-app-footer app) name)
               (%pi-app-session-file-set! app path)
               (when (and (string? path) (file-exists? path))
                 (let* ((st (pi-get-session-stats path)) (toks (pi-session-stats-tokens st)))
                   (%pi-app-tokens-set! app toks)
                   (pi-footer-set-token-stats! (%pi-app-footer app)
                     toks
                     #f
                     (pi-session-context-usage path (pi-footer-context-window (%pi-app-footer app)))
                   ) ;pi-footer-set-token-stats!
                 ) ;let*
               ) ;when
               (let-values (((applied? note label) (%apply-resume-state! app state)))
                 (if applied?
                   (container-add! (%pi-app-chat app)
                     (make-assistant-card (string-append base
                                            (if label (string-append " (" label ")") "")
                                            (if note (string-append " (" note ")") "")
                                          ) ;string-append
                     ) ;make-assistant-card
                   ) ;container-add!
                   (container-add! (%pi-app-chat app)
                     (make-tool-card "resume" '() 'error (string-append base " (" note ")"))
                   ) ;container-add!
                 ) ;if
               ) ;let-values
               (pi-app-publish-request-selection! app)
               (pi-app-render! app)
             ) ;let*
            ) ;
            ((session_resume_error)
             (container-add! (%pi-app-chat app)
               (make-tool-card "resume" '() 'error (cadr ev))
             ) ;container-add!
             (pi-app-render! app)
            ) ;
            (else #f)
      ) ;case
    ) ;define

  ) ;begin
) ;define-library
