;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License

;; Review 模式切换控制通道的前台辅助：保存前台用户选择的模式与当前轮次，
;; 组合并弱化 review-mode 状态栏文案，并在任务结算时清除活动标志与残留切换指令。
(define-library (gfcode app interactive review-control)
  (export pi-app-reset-review-control! pi-app-review-control-switch!
    pi-app-review-sync-from-backend! %review-mode-hint-auto
    %review-mode-hint-manual
  ) ;export
  (import (scheme base)
    (scheme char)
    (liii go)
    (liii string)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive views theme)
  ) ;import
  (begin

    (define %mode-hint-sep " · ")
    (define %review-mode-hint-auto " · /review: switch to manual")
    (define %review-mode-hint-manual " · /review --auto: switch to auto")
    (define %review-round-prefix " · round ")

    (define (review-fix-active? app)
      (let ((ui (%pi-app-extension-ui app)))
        (and (extension-ui-state-ref ui 'status "review-fix") #t)
      ) ;let
    ) ;define

    (define (%dim-suffix text)
      (let ((idx (string-position %mode-hint-sep text)))
        (if (not idx)
          text
          (string-append (substring text 0 idx)
            %fg-dim
            (substring text idx (string-length text))
            %ansi-reset
          ) ;string-append
        ) ;if
      ) ;let
    ) ;define

    (define (review-mode-text app)
      (let* ((mode (%pi-app-review-user-mode app)) (round (%pi-app-review-round app)))
        (cond ((not mode) #f)
              ((eq? mode 'auto)
               (string-append "🔍 review --auto"
                 %review-round-prefix
                 (number->string (max 1 (or round 1)))
                 %review-mode-hint-auto
               ) ;string-append
              ) ;
              (else (string-append "🔍 review" %review-mode-hint-manual))
        ) ;cond
      ) ;let*
    ) ;define

    (define (store-review-mode! app text)
      (let ((ui (%pi-app-extension-ui app)))
        (if text
          (extension-ui-state-set! ui 'status "review-mode" (%dim-suffix text))
          (extension-ui-state-remove! ui 'status "review-mode")
        ) ;if
      ) ;let
    ) ;define

    (define (sync-display! app)
      (if (review-fix-active? app)
        (store-review-mode! app #f)
        (store-review-mode! app (review-mode-text app))
      ) ;if
    ) ;define

    (define (pi-app-review-sync-status! app)
      (sync-display! app)
    ) ;define

    (define (pi-app-review-control-switch! app auto?)
      (%pi-app-review-user-mode-set! app (if auto? 'auto 'manual))
      (when (and auto? (not (%pi-app-review-round app)))
        (%pi-app-review-round-set! app 1)
      ) ;when
      (sync-display! app)
    ) ;define

    (define (parse-backend-round text)
      (let ((pos (string-position "round " text)))
        (and pos
          (let loop
            ((i (+ pos 6)) (acc 0))
            (if (and (< i (string-length text)) (char-numeric? (string-ref text i)))
              (loop (+ i 1) (+ (* acc 10) (- (char->integer (string-ref text i)) 48)))
              (and (> i (+ pos 6)) acc)
            ) ;if
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    (define (pi-app-review-sync-from-backend! app value)
      (cond ((not (string? value)) (store-review-mode! app #f))
            (else
              (let ((auto? (string-contains? value "--auto")) (round (parse-backend-round value)))
                (unless (%pi-app-review-user-mode app)
                  (%pi-app-review-user-mode-set! app (if auto? 'auto 'manual))
                ) ;unless
                (when round
                  (%pi-app-review-round-set! app round)
                ) ;when
                (sync-display! app)
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (pi-app-reset-review-control! app)
      (%pi-app-review-active?-set! app #f)
      (%pi-app-review-user-mode-set! app #f)
      (%pi-app-review-round-set! app #f)
      (extension-ui-state-remove! (%pi-app-extension-ui app) 'status "review-mode")
      (let ((chan (pi-app-review-control-chan app)))
        (when chan
          (let loop
            ()
            (let ((msg (catch #t (lambda () (chan-try-recv! chan #f)) (lambda args #f))))
              (when (and (pair? msg) (not (eof-object? msg)))
                (loop)
              ) ;when
            ) ;let
          ) ;let
        ) ;when
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
