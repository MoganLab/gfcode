;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License

;; Review 模式切换控制通道的前台辅助：任务结算时清除活动标志并排空
;; 残留切换指令，避免下一次 Review 被旧指令误切换。
(define-library (gfcode app interactive review-control)
  (export pi-app-reset-review-control!)
  (import (scheme base) (liii go) (gfcode app interactive state))
  (begin

    (define (pi-app-reset-review-control! app)
      (%pi-app-review-active?-set! app #f)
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
