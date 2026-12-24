;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; /model 命令：选择器交互、精确引用切换、thinking 联动与持久化
;; （对齐上游 handleModelCommand + session.setModel）
(define-library (gfcode app interactive app-model)
  (export pi-app-model-command? pi-app-submit-model! pi-app-apply-model-ui!
    pi-app-model-catalog pi-app-refresh-thinking! pi-app-restore-model!
  ) ;export
  (import (scheme base)
    (scheme char)
    (scheme write)
    (liii go)
    (liii string)
    (liii list)
    (liii path)
    (liii tui)
    (liii pi agent queue)
    (liii pi ai models)
    (only (liii pi ai providers registry) pi-provider-catalog?)
    (liii pi ai thinking)
    (liii pi code config)
    (liii pi code config settings)
    (liii pi code config user-catalog)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive render)
    (gfcode app interactive views)
    (gfcode app interactive footer)
    (gfcode app interactive thinking)
    (gfcode app interactive app-thinking)
    (gfcode app interactive app-selection)
    (gfcode app interactive model-selector)
  ) ;import
  (begin

    (define (pi-app-model-catalog . opt-config-dir)
      (let* ((config-dir (if (pair? opt-config-dir) (car opt-config-dir) (gf-get-config-dir))
             ) ;config-dir
             (dir-path (if (string? config-dir) (path config-dir) config-dir))
             (dir-str (if (string? config-dir) config-dir (path->string config-dir)))
             (models-store (pi-build-user-catalog dir-str))
             (models (pi-usable-models models-store))
             (raw-settings (pi-read-json-file (path-join dir-path "settings.json")))
             (p (and (pair? raw-settings) (json-dict-ref raw-settings "defaultProvider" #f)))
             (m (and (pair? raw-settings) (json-dict-ref raw-settings "defaultModel" #f)))
             (default-model
               (if
                 (and (string? p)
                   (not (string-null? (string-trim-both p)))
                   (string? m)
                   (not (string-null? (string-trim-both m)))
                 ) ;and
                 (list (cons 'provider p) (cons 'id m))
                 #f
               ) ;if
             ) ;default-model
            ) ;
        (values models default-model)
      ) ;let*
    ) ;define

    (define %model-quick-commands
      (list (cons "/fast" "all-in-one/fast") (cons "/best" "all-in-one/best"))
    ) ;define

    (define (%quick-command-target text)
      (let loop
        ((rest %model-quick-commands))
        (cond ((not (pair? rest)) #f)
              ((equal? (car (car rest)) text) (cdr (car rest)))
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-app-model-command? text)
      (or (string=? text "/model")
        (string-starts? text "/model ")
        (and (%quick-command-target text) #t)
      ) ;or
    ) ;define

    (define (%model-ref model key)
      (let ((k-str (if (symbol? key) (symbol->string key) key))
            (k-sym (if (symbol? key) key (string->symbol key)))
           ) ;
        (or (cdr (or (assoc key model) '(#f . #f)))
          (cdr (or (assoc k-sym model) '(#f . #f)))
          (cdr (or (assoc k-str model) '(#f . #f)))
        ) ;or
      ) ;let
    ) ;define

    (define (%find-exact-model query models)
      (let ((q (string-downcase (string-trim-both query))))
        (find
          (lambda (model)
            (or (string=? (string-downcase (%model-ref model 'id)) q)
              (string=? (string-append (string-downcase (%model-ref model 'provider))
                          "/"
                          (string-downcase (%model-ref model 'id))
                        ) ;string-append
                q
              ) ;string=?
            ) ;or
          ) ;lambda
          (or models '())
        ) ;find
      ) ;let
    ) ;define

    (define (%record-model-change! app provider model-id)
      (unless (equal? provider "all-in-one")
        (catch #t
          (lambda ()
            (chan-send! (pi-app-jobs-chan app)
              (list 'session_state
                "model_change"
                (list (cons "provider" provider) (cons "modelId" model-id))
              ) ;list
              1000
            ) ;chan-send!
          ) ;lambda
          (lambda (tag . args)
            (container-add! (%pi-app-chat app)
              (make-tool-card "session" '() 'error "Failed to record model change")
            ) ;container-add!
          ) ;lambda
        ) ;catch
      ) ;unless
    ) ;define

    (define (%app-model-thinking-level app provider model-id)
      (let ((wanted (string-append provider "/" model-id))
            (levels (pi-app-model-thinking-levels app))
           ) ;
        (let loop
          ((rest levels))
          (cond ((not (pair? rest)) #f)
                ((not (pair? (car rest))) (loop (cdr rest)))
                ((equal? (car (car rest)) wanted) (cdr (car rest)))
                (else (loop (cdr rest)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (pi-app-apply-model-ui! app model)
      (let* ((provider (%model-ref model 'provider))
             (model-id (%model-ref model 'id))
             (supports? (and (%model-ref model 'reasoning) #t))
             (available (or (%model-ref model 'thinking-levels) '()))
             (requested (or (%app-model-thinking-level app provider model-id)
                          (pi-app-default-thinking-level app)
                          pi-default-thinking-level
                        ) ;or
             ) ;requested
             (new-tl (and (pair? available) (pi-clamp-thinking-level requested available)))
            ) ;
        (%pi-app-provider-set! app provider)
        (%pi-app-model-set! app model-id)
        (%pi-app-supports-thinking?-set! app supports?)
        (%pi-app-available-thinking-levels-set! app available)
        (let ((cw (%model-ref model 'contextWindow)))
          (pi-footer-set-model! (%pi-app-footer app) provider model-id supports? cw)
        ) ;let
        (%pi-app-thinking-level-explicit?-set! app #f)
        (pi-app-apply-thinking-level-ui! app new-tl)
      ) ;let*
    ) ;define

    (define (%apply-model! app model persist?)
      (let* ((old-provider (pi-app-provider app))
             (old-model (pi-app-model app))
             (provider (%model-ref model 'provider))
             (model-id (%model-ref model 'id))
             (model-mode? (or (extension-ui-state-ref (%pi-app-extension-ui app) 'status "plan-mode")
                            (%pi-app-review-active? app)
                          ) ;or
             ) ;model-mode?
             (changed? (not (and (equal? old-provider provider) (equal? old-model model-id)))
             ) ;changed?
            ) ;
        (when model-mode?
          (pi-footer-set-model-override! (%pi-app-footer app) #f #f #f)
        ) ;when
        (pi-app-apply-model-ui! app model)
        (when persist?
          (let ((save (%pi-app-on-save-model app)))
            (when (procedure? save)
              (save provider model-id)
            ) ;when
          ) ;let
        ) ;when
        (when changed?
          (%record-model-change! app provider model-id)
        ) ;when
        (pi-app-publish-request-selection! app model-mode?)
        (%pi-app-active-selector-set! app #f)
        (editor-set-focused! (pi-app-editor app) #t)
        (scroll-view-invalidate! (pi-app-scroll-view app))
        (container-add! (%pi-app-chat app)
          (make-assistant-card (if persist?
                                 (string-append "Default model: " provider "/" model-id)
                                 (string-append "Model: " model-id)
                               ) ;if
          ) ;make-assistant-card
        ) ;container-add!
        (pi-app-render! app)
      ) ;let*
    ) ;define

    (define (%show-model-selector! app initial-search)
      (editor-set-focused! (pi-app-editor app) #f)
      (%pi-app-active-selector-set! app
        (make-model-selector (list (cons 'provider (pi-app-provider app)) (cons 'id (pi-app-model app)))
          (%pi-app-default-model app)
          (pi-app-models app)
          (lambda (model) (%apply-model! app model #f))
          (lambda () (pi-app-close-selector! app))
          (lambda (model) (%apply-model! app model #t))
          initial-search
        ) ;make-model-selector
      ) ;%pi-app-active-selector-set!
      (pi-app-render! app)
    ) ;define

    (define (pi-app-restore-model! app provider model-id)
      (pi-footer-set-model-override! (%pi-app-footer app) #f #f #f)
      (let* ((changed?
               (not (and (equal? provider (pi-app-provider app))
                      (equal? model-id (pi-app-model app))
                    ) ;and
               ) ;not
             ) ;changed?
             (model
               (find
                 (lambda (m)
                   (and (equal? provider (%model-ref m 'provider))
                     (equal? model-id (%model-ref m 'id))
                   ) ;and
                 ) ;lambda
                 (pi-app-models app)
               ) ;find
             ) ;model
            ) ;
        (pi-app-apply-model-ui! app
          (or model (list (cons 'provider provider) (cons 'id model-id)))
        ) ;pi-app-apply-model-ui!
        (when changed?
          (%record-model-change! app provider model-id)
        ) ;when
      ) ;let*
      (%pi-app-thinking-level-explicit?-set! app #f)
      (pi-app-publish-request-selection! app)
      (pi-app-render! app)
    ) ;define

    (define* (pi-app-refresh-thinking! app models (synced-provider #f) (login? #f))
      (let* ((provider (pi-app-provider app))
             (id (pi-app-model app))
             (current
               (find
                 (lambda (m)
                   (and (equal? provider (%model-ref m 'provider)) (equal? id (%model-ref m 'id)))
                 ) ;lambda
                 models
               ) ;find
             ) ;current
             (target (or synced-provider provider))
             (candidate
               (and
                 (or
                   (and login? synced-provider (not (and current (equal? provider target))))
                   (and (equal? id "") (pi-provider-catalog? target))
                 ) ;or
                 (find (lambda (m) (equal? target (%model-ref m 'provider))) models)
               ) ;and
             ) ;candidate
             (removed? (and (not candidate)
                         (not current)
                         (pi-provider-catalog? provider)
                         (not (equal? id ""))
                       ) ;and
             ) ;removed?
            ) ;
        (when removed?
          (container-add! (%pi-app-chat app)
            (make-assistant-card (string-append provider "/" id
                                   " is no longer available. Use /model to select a model or /login to sync."
                                 ) ;string-append
            ) ;make-assistant-card
          ) ;container-add!
        ) ;when
        (pi-app-apply-model-ui! app
          (or candidate
            current
            (list (cons 'provider provider) (cons 'id (if removed? "" id)))
          ) ;or
        ) ;pi-app-apply-model-ui!
        (when (and login? candidate)
          (%record-model-change! app target (pi-app-model app))
        ) ;when
        (pi-app-publish-request-selection! app)
      ) ;let*
    ) ;define*

    (define (pi-app-submit-model! app text)
      (editor-set-text! (pi-app-editor app) "")
      (let ((quick (%quick-command-target text)))
        (if quick
          (let ((model (%find-exact-model quick (pi-app-models app))))
            (if model
              (%apply-model! app model #f)
              (pi-app-flash! app
                (string-append quick " is not configured. Run gf pi config to configure it.")
              ) ;pi-app-flash!
            ) ;if
          ) ;let
          (let* ((query (string-trim-both (substring text 6)))
                 (model (and (not (string-null? query)) (%find-exact-model query (pi-app-models app)))
                 ) ;model
                ) ;
            (if model (%apply-model! app model #f) (%show-model-selector! app query))
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
