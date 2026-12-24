;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License.
;;
;; 鼠标事件接入：
;; 1. 选区状态机：对 press, drag, release 进行分流，管理全屏视口选区，
;;    并在 release 时自动复制选区（copy-on-select，对齐上游 copyOnSelect）
;; 2. 卡片点击派发：把屏幕坐标的鼠标事件换算为 doc 逻辑行后派发给 doc 组件树，
;;    由各卡片自带的 mouse-region 回调完成点击切换展开（对齐上游 pi
;;    tool-execution.ts 的 createResultRegion：click + left 且已完成时翻转）。

(define-library (gfcode app interactive app-mouse)
  (export pi-app-dispatch-mouse! pi-app-handle-selection-mouse!
    pi-app-copy-selection! pi-app-handle-scroll-hint-mouse!
  ) ;export
  (import (scheme base)
    (liii tui)
    (liii tui clipboard)
    (liii tui mouse)
    (liii tui scroll-view)
    (gfcode app interactive state)
    (gfcode app interactive selection)
    (gfcode app interactive render)
  ) ;import
  (begin

    (define (copy-frame-text app frame)
      (let* ((sel (pi-app-selection app))
             (end (selection-end sel))
             (width (car (terminal-size (pi-app-term app))))
            ) ;
        (selection-extract-text frame
          (selection-start sel)
          (if
            (and (>= (car end) (- width 1))
              (<= 0 (cdr end))
              (< (cdr end) (length frame))
              (> (display-width (list-ref frame (cdr end))) width)
            ) ;and
            (cons (display-width (list-ref frame (cdr end))) (cdr end))
            end
          ) ;if
        ) ;selection-extract-text
      ) ;let*
    ) ;define

    (define (pi-app-copy-selection! app)
      (and (pi-app-selection-active? app)
        (let-values (((frame _) (pi-app-frame-lines app)))
          (let ((text (copy-frame-text app frame)))
            (and (string? text)
              (> (string-length text) 0)
              (begin
                (clipboard-copy! (pi-app-term app) text)
                (pi-app-flash! app "Copied!")
                #t
              ) ;begin
            ) ;and
          ) ;let
        ) ;let-values
      ) ;and
    ) ;define

    (define (pi-app-handle-selection-mouse! app ev)
      (case (mouse-event-type ev)
            ((press)
             (if (eq? (mouse-event-button ev) 'left)
               (let* ((x (mouse-event-x ev))
                      (y (mouse-event-y ev))
                      (was-active? (pi-app-selection-active? app))
                     ) ;
                 (pi-app-selection-set! app (make-selection-range (cons x y) (cons x y) #f))
                 was-active?
               ) ;let*
               #f
             ) ;if
            ) ;
            ((drag)
             (let ((sel (pi-app-selection app)))
               (if
                 (and sel
                   (or (eq? (mouse-event-button ev) 'left) (eq? (mouse-event-button ev) 'none))
                 ) ;and
                 (let* ((x (mouse-event-x ev))
                        (y (mouse-event-y ev))
                        (a (selection-anchor sel))
                        (moved?
                          (or (not (= x (car a))) (not (= y (cdr a))))
                        ) ;moved?
                       ) ;
                   (if moved?
                     (begin
                       (pi-app-selection-set! app (make-selection-range a (cons x y) #t))
                       #t
                     ) ;begin
                     #f
                   ) ;if
                 ) ;let*
                 #f
               ) ;if
             ) ;let
            ) ;
            ((release)
             (let ((sel (pi-app-selection app)))
               (if (and sel (selection-active? sel))
                 (begin
                   (pi-app-copy-selection! app)
                   #t
                 ) ;begin
                 #f
               ) ;if
             ) ;let
            ) ;
            ((click)
             (if (pi-app-selection-active? app) (begin (pi-app-selection-clear! app) #t) #f)
            ) ;
            (else #f)
      ) ;case
    ) ;define

    (define (pi-app-dispatch-mouse! app ev)
      (let* ((sv (pi-app-scroll-view app))
             (h (scroll-view-height sv))
             (y (mouse-event-y ev))
            ) ;
        (if (or (<= h 0) (>= y h))
          #f
          (component-handle-mouse! (%pi-app-doc app)
            (make-mouse-event (mouse-event-type ev)
              (mouse-event-button ev)
              (mouse-event-x ev)
              (+ y (scroll-view-offset sv))
              (mouse-event-shift? ev)
              (mouse-event-ctrl? ev)
              (mouse-event-alt? ev)
              (mouse-event-time ev)
            ) ;make-mouse-event
          ) ;component-handle-mouse!
        ) ;if
      ) ;let*
    ) ;define

    (define (pi-app-handle-scroll-hint-mouse! app ev)
      (let ((rect (pi-app-scroll-hint-rect app)))
        (if (and rect
              (eq? (mouse-event-type ev) 'press)
              (eq? (mouse-event-button ev) 'left)
            ) ;and
          (let ((row (car rect))
                (col (cadr rect))
                (width (caddr rect))
                (x (mouse-event-x ev))
                (y (mouse-event-y ev))
               ) ;
            (if (and (= y row) (>= x col) (< x (+ col width)))
              (begin
                (pi-app-scroll-bottom! app)
                (pi-app-selection-clear! app)
                #t
              ) ;begin
              #f
            ) ;if
          ) ;let
          #f
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
