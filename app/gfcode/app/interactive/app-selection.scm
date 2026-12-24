;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 独立于 jobs-chan 的“最新请求选择”通道发布辅助（latest-wins）。
;; 集中发布规则，避免 /model 与 /thinking 各复制一套导致互相覆盖。
(define-library (gfcode app interactive app-selection)
  (export pi-app-publish-request-selection!)
  (import (scheme base) (liii go) (liii tui) (gfcode app interactive state))
  (begin

    (define* (pi-app-publish-request-selection! app (model-selected? #f))
      (let ((ch (pi-app-request-selection-chan app)))
        (let drain
          ()
          (let ((old (catch #t (lambda () (chan-try-recv! ch #f)) (lambda args #f))))
            (when (pair? old)
              (when (memq 'model_select old)
                (set! model-selected? #t)
              ) ;when
              (drain)
            ) ;when
          ) ;let
        ) ;let
        (catch #t
          (lambda ()
            (chan-send! ch
              (append (list (pi-app-provider app)
                        (pi-app-model app)
                        (pi-app-thinking-level app)
                        (pi-app-thinking-level-explicit? app)
                      ) ;list
                (if model-selected? '(model_select) '())
              ) ;append
              1000
            ) ;chan-send!
          ) ;lambda
          (lambda (tag . args)
            (container-add! (%pi-app-chat app)
              (make-tool-card "session" '() 'error "Failed to publish model selection")
            ) ;container-add!
          ) ;lambda
        ) ;catch
      ) ;let
    ) ;define*

  ) ;begin
) ;define-library
