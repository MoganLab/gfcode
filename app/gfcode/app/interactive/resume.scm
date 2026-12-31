;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; --resume 的轻量启动 TUI：返回所选文件路径，取消时返回 #f。
(define-library (gfcode app interactive resume)
  (import (scheme base)
    (liii time)
    (liii tui)
    (liii pi ai config runtime)
    (liii pi code cli args)
    (liii pi code core session-manager)
    (liii pi code core session-list)
    (gfcode app interactive session-selector)
  ) ;import
  (export pi-run-session-selector pi-load-resume-sessions pi-resolve-history-file)
  (begin

    (define (pi-resolve-history-file parsed cfg cwd)
      (if (pi-args-ref parsed 'no-session)
        #f
        (let ((explicit (pi-args-ref parsed 'session-file)))
          (or
            (and explicit
              (catch #t
                (lambda ()
                  (resolve-resume-session-file parsed (resolve-session-dir parsed cfg cwd))
                ) ;lambda
                (lambda args #f)
              ) ;catch
            ) ;and
            (and (pi-args-ref parsed 'continue)
              (catch #t
                (lambda ()
                  (resolve-resume-session-file parsed (resolve-session-dir parsed cfg cwd))
                ) ;lambda
                (lambda args #f)
              ) ;catch
            ) ;and
          ) ;or
        ) ;let
      ) ;if
    ) ;define

    (define (pi-load-resume-sessions parsed cfg cwd)
      (let* ((current-dir (resolve-session-dir parsed cfg cwd))
             (agent-dir (pi-cfg-ref cfg 'agent-dir))
             (default-layout? (string=? current-dir (get-session-dir agent-dir cwd)))
             (current (pi-list-session-infos current-dir))
            ) ;
        (values current
          (lambda ()
            (if default-layout?
              (pi-list-session-infos (get-sessions-root agent-dir) #t)
              current
            ) ;if
          ) ;lambda
        ) ;values
      ) ;let*
    ) ;define

    (define* (pi-run-session-selector current-sessions all-sessions (terminal #f))
      (let* ((term (or terminal (make-standard-terminal :inline #t)))
             (screen (make-main-screen term :auto-hide-cursor #t))
             (selected #f)
             (done? #f)
             (selector (make-session-selector current-sessions
                         all-sessions
                         (lambda (path) (set! selected path) (set! done? #t))
                         (lambda () (set! done? #t))
                         :incremental #t
                       ) ;make-session-selector
             ) ;selector
             (render!
               (lambda ()
                 (screen-render! screen (component-render selector (car (terminal-size term))))
               ) ;lambda
             ) ;render!
            ) ;
        (dynamic-wind (lambda ()
                        (terminal-enter-raw-mode! term)
                        (terminal-hide-cursor! term)
                        (render!)
                      ) ;lambda
          (lambda ()
            (let loop
              ()
              (unless done?
                (let ((key (terminal-poll-key term)))
                  (if key
                    (begin
                      (component-handle-input selector key)
                      (render!)
                    ) ;begin
                    (let ((step (session-selector-step-index! selector)))
                      (when (eq? step 'updated)
                        (render!)
                      ) ;when
                      (unless step
                        (sleep 0.02)
                      ) ;unless
                    ) ;let
                  ) ;if
                  (loop)
                ) ;let
              ) ;unless
            ) ;let
          ) ;lambda
          (lambda ()
            (terminal-set-cursor! term
              0
              (max (length (screen-lines screen)) (terminal-max-y term))
            ) ;terminal-set-cursor!
            (terminal-show-cursor! term)
            (terminal-exit-raw-mode! term)
            (terminal-write term "\r\n")
            (terminal-flush term)
          ) ;lambda
        ) ;dynamic-wind
        selected
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
