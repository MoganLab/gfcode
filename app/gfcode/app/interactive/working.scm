;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 模仿 pi 的 Working 流式特效：
;; 任务执行期间，编辑器上边框嵌入盲文点阵 spinner + "Working" 提示，
;; 80ms 一帧循环滚动，全部使用 pi 的紫色主题色渲染
(define-library (gfcode app interactive working)
  (export make-working-indicator working-indicator? working-frame
    working-frame-index working-advance! working-reset! working-last-tick
    working-last-tick-set! working-border-line %working-frame-interval-ms
  ) ;export
  (import (scheme base) (liii string) (liii unicode) (liii tui text-width))
  (begin

    (define %working-frames
      (list "⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
    ) ;define
    (define %working-frame-interval-ms 80)

    (define %ansi-reset "\x1b;[0m")

    (define-record-type <working-indicator>
      (%make-working-indicator frame-index last-tick)
      working-indicator?
      (frame-index %working-frame-index %working-frame-index-set!)
      (last-tick working-last-tick working-last-tick-set!)
    ) ;define-record-type

    (define (make-working-indicator)
      (%make-working-indicator 0 #f)
    ) ;define

    (define (working-frame ind)
      (list-ref %working-frames (%working-frame-index ind))
    ) ;define

    (define (working-frame-index ind)
      (%working-frame-index ind)
    ) ;define

    (define (working-advance! ind)
      (%working-frame-index-set! ind
        (modulo (+ (%working-frame-index ind) 1) (length %working-frames))
      ) ;%working-frame-index-set!
    ) ;define

    (define (working-reset! ind)
      (%working-frame-index-set! ind 0)
      (working-last-tick-set! ind #f)
    ) ;define

    (define (working-border-line ind width color)
      (let* ((prefix (string-append "── " (working-frame ind) " Working "))
             (fill (max 0 (- width (display-width prefix))))
             (dashes (utf8-make-string fill #\─))
            ) ;
        (string-append color prefix dashes %ansi-reset)
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
