;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive handler)
  (export make-tui-agent-handler)
  (import (scheme base)
    (liii pi code config)
    (liii pi agent queue)
    (gfcode app interactive app)
    (gfcode app interactive worker)
    (liii pi code modes flow)
  ) ;import
  (begin

    (define* (make-tui-agent-handler parsed cfg (runner run-session-flow))
      (lambda (app user-text)
        (let ((cred-msg (pi-missing-credential-msg cfg)))
          (if cred-msg
            (begin
              (pi-app-add-tool-result! app "auth" '() 'error cred-msg)
              (pi-queue-finish-task! (pi-app-queue app))
              (pi-app-drain-queue! app)
            ) ;begin
            (let ((ch (pi-app-event-chan app))
                  (cfg* (pi-cfg-with-thinking cfg (pi-app-thinking-level app)))
                 ) ;
              (runner parsed cfg* user-text (make-tui-emit ch) (lambda (res-msgs) #t))
              (pi-app-poll-events! app)
            ) ;let
          ) ;if
        ) ;let
      ) ;lambda
    ) ;define*

  ) ;begin
) ;define-library
