;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 渲染层：全屏（备用屏）整帧布局。
;;
;; 帧结构（自上而下）：
;;   [对话记录视口]  可滚动，页眉与消息卡片都在其中，follow 末尾
;;   [待发送队列卡片]
;;   [输入区]        busy 时上边框替换为 Working 动画行
;;   [斜杠命令菜单]
;;   [页脚]
;; 对齐上游 packages/coding-agent/src/modes/interactive/chat-viewport.ts：
;; transcript 占据剩余空间（grow），dock 固定在底部。
(define-library (gfcode app interactive render)
  (export pi-app-render! pi-app-frame-lines pi-app-transcript-lines
    %pi-app-working-border-row %pi-app-render-working-border!
    %pi-app-handle-resize! pi-app-scroll-up! pi-app-scroll-down!
    pi-app-scroll-top! pi-app-scroll-bottom! pi-app-scroll-line-up!
    pi-app-scroll-line-down!
  ) ;export
  (import (scheme base)
    (liii string)
    (liii list)
    (liii os)
    (liii tui)
    (only (liii tui component) component-data)
    (liii pi agent queue)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive widget-render)
    (gfcode app interactive selection)
    (gfcode app interactive views)
    (gfcode app interactive views theme)
    (gfcode app interactive working)
    (gfcode app interactive thinking)
    (gfcode app interactive thinking-selector)
    (gfcode app interactive model-selector)
    (gfcode app interactive session-selector)
    (gfcode app interactive login-selector)
    (gfcode app interactive login-dialog)
    (gfcode app interactive headless-login)
    (gfcode app interactive login-device-code)
    (gfcode view preview)
  ) ;import
  (begin

    (define %pi-editor-chrome-lines 1)

    (define (%pi-editor-max-lines rows footer-lines menu-lines pending-lines)
      (let* ((rows (max 4 rows))
             (reserved (+ footer-lines menu-lines pending-lines %pi-editor-chrome-lines))
             (by-ratio (max 1 (quotient rows 3)))
             (by-space (max 1 (- rows reserved)))
            ) ;
        (max 1 (min by-ratio by-space))
      ) ;let*
    ) ;define

    (define (%pi-split-lines items)
      (append-map (lambda (item)
                    (if (string-contains? item "\n") (string-split item "\n") (list item))
                  ) ;lambda
        items
      ) ;append-map
    ) ;define

    (define (%composite-flash-line line flash-text width)
      (let* ((label (string-append " " flash-text " ")) (label-w (display-width label)))
        (if (or (<= width 0) (>= label-w width))
          line
          (let* ((start-col (- width label-w))
                 (overlay (string-append "\x1b;[7m" label "\x1b;[27m"))
                 (base-cut (truncate-to-width line start-col ""))
                 (cut-w (display-width base-cut))
                 (pad (make-string (max 0 (- start-col cut-w)) #\space))
                ) ;
            (string-append base-cut pad "\x1b;[0m" overlay "\x1b;[0m")
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define

    (define (completion-menu-lines app menu w)
      (if menu
        (let* ((lines (%pi-split-lines (component-render menu w)))
               (ctx (pi-completion-assoc-ref (%pi-app-completion app) 'context))
              ) ;
          (if (and ctx (eq? (car ctx) 'at-file))
            (append lines (make-list (max 0 (- 6 (length lines))) ""))
            lines
          ) ;if
        ) ;let*
        '()
      ) ;if
    ) ;define

    (define (%extension-custom-cursor-position comp w)
      (let ((d (component-data comp)))
        (if (and (pair? d) (eq? (car d) 'extension-custom))
          (let ((cp-proc (cadr d)))
            (if (procedure? cp-proc) (cp-proc w) #f)
          ) ;let
          #f
        ) ;if
      ) ;let
    ) ;define

    (define (selector-position comp w)
      (cond ((thinking-selector? comp) (thinking-selector-cursor-position comp))
            ((model-selector? comp) (model-selector-cursor-position comp))
            ((session-selector? comp) (session-selector-cursor-position comp))
            ((login-selector? comp) (login-selector-cursor-position comp))
            ((login-dialog? comp) (login-dialog-cursor-position comp))
            ((headless-login? comp) (headless-login-cursor-position comp w))
            ((login-device-code? comp) (login-device-code-cursor-position comp))
            ((%extension-custom-cursor-position comp w))
            (else '(6 2))
      ) ;cond
    ) ;define

    (define (pi-app-frame-lines app)
      (let* ((term (%pi-app-term app))
             (size (terminal-size term))
             (w (car size))
             (rows (cadr size))
             (q (pi-app-queue app))
             (pending-box (%pi-app-pending-box app))
             (ed (pi-app-editor app))
             (active-selector (pi-app-active-selector app))
             (input-component (or active-selector ed))
             (ui-state (%pi-app-extension-ui app))
             (fullscreen-preview? (and active-selector (preview-fullscreen? active-selector w))
             ) ;fullscreen-preview?
             (footer-lines
               (if fullscreen-preview?
                 '()
                 (append (flat-line-list (fit-status-lines (extension-ui-state-status-values ui-state) w)
                         ) ;flat-line-list
                   (flat-line-list (extension-ui-state-widget-values ui-state 'legacy))
                   (%pi-split-lines (component-render (%pi-app-footer app) w))
                 ) ;append
               ) ;if
             ) ;footer-lines
             (above-widget-lines (if fullscreen-preview?
                                   '()
                                   (widgets-visible-lines (extension-ui-state-widget-values ui-state 'above) w)
                                 ) ;if
             ) ;above-widget-lines
             (below-widget-lines (if fullscreen-preview?
                                   '()
                                   (widgets-visible-lines (extension-ui-state-widget-values ui-state 'below) w)
                                 ) ;if
             ) ;below-widget-lines
             (menu (and (not active-selector) (pi-app-completion-menu app)))
             (menu-lines (completion-menu-lines app menu w))
             (n-footer (length footer-lines))
             (n-menu (length menu-lines))
             (add-queued!
               (lambda (prefix items)
                 (for-each
                   (lambda (t)
                     (container-add! pending-box (make-queued-card (string-append prefix t)))
                   ) ;lambda
                   items
                 ) ;for-each
               ) ;lambda
             ) ;add-queued!
            ) ;
        (container-clear! pending-box)
        (when (pi-queue-busy? q)
          (add-queued! "Steering: " (%pi-app-steering-pending app))
          (add-queued! "Follow-up: " (%pi-app-follow-up-pending app))
          (when (or (pair? (%pi-app-steering-pending app))
                  (pair? (%pi-app-follow-up-pending app))
                ) ;or
            (container-add! pending-box (make-queued-card (pi-pending-hint-line)))
          ) ;when
          (let ((items (pi-queue-items q)))
            (unless (null? items)
              (container-add! pending-box (make-queued-card (car items)))
            ) ;unless
          ) ;let
        ) ;when
        (let* ((n-above (length above-widget-lines))
               (n-below (length below-widget-lines))
               (pending-lines (pi-clip-pending-lines (%pi-split-lines (component-render pending-box w))
                                rows
                                (+ n-footer n-above n-below)
                                n-menu
                                w
                              ) ;pi-clip-pending-lines
               ) ;pending-lines
               (ed-lines
                 (let* ((_
                          (unless active-selector
                            (editor-set-max-lines! ed
                              (%pi-editor-max-lines rows
                                (+ n-footer n-above n-below)
                                n-menu
                                (length pending-lines)
                              ) ;%pi-editor-max-lines
                            ) ;editor-set-max-lines!
                          ) ;unless
                        ) ;_
                        (raw (%pi-split-lines (component-render input-component w)))
                       ) ;
                   (if (and (not active-selector) (pi-queue-busy? q) (pair? raw) %pi-editor-top-border)
                     (cons (working-border-line (pi-app-working app)
                             w
                             (pi-thinking-border-color (pi-app-thinking-level app))
                           ) ;working-border-line
                       (cdr raw)
                     ) ;cons
                     raw
                   ) ;if
                 ) ;let*
               ) ;ed-lines
               (dock-lines (append pending-lines above-widget-lines ed-lines
                             below-widget-lines menu-lines footer-lines
                           ) ;append
               ) ;dock-lines
               (transcript-height
                 (if active-selector
                   (max 0 (- rows (length dock-lines)))
                   (max 1 (- rows (length dock-lines)))
                 ) ;if
               ) ;transcript-height
               (transcript-lines
                 (let* ((visible (scroll-view-render-lines (pi-app-scroll-view app) w transcript-height)
                        ) ;visible
                        (padded
                          (append visible (make-list (max 0 (- transcript-height (length visible))) ""))
                        ) ;padded
                        (n (length padded))
                       ) ;
                   (if
                     (and (not (scroll-view-follow? (pi-app-scroll-view app))) (> n 0))
                     (let* ((label " ↓ Jump to latest message · Ctrl+End ")
                            (label-w (display-width label))
                            (col (max 0 (quotient (- w label-w) 2)))
                            (max-right (max 0 (- w 1)))
                            (eff-w (max 0 (min label-w (- max-right col))))
                            (row (- transcript-height 1))
                           ) ;
                       (%pi-app-scroll-hint-rect-set! app (if (> eff-w 0) (list row col eff-w) #f))
                       (append (take padded (- n 1)) (list (%pi-scroll-hint-line w)))
                     ) ;let*
                     (begin
                       (%pi-app-scroll-hint-rect-set! app #f)
                       padded
                     ) ;begin
                   ) ;if
                 ) ;let*
               ) ;transcript-lines
               (frame (append transcript-lines dock-lines))
               (rendered-frame
                 (let* ((sel-frame (if (pi-app-selection-active? app)
                                     (highlight-selection-lines frame (pi-app-selection app))
                                     frame
                                   ) ;if
                        ) ;sel-frame
                        (flash-msg (pi-app-flash-message app))
                       ) ;
                   (if (and flash-msg (pair? sel-frame))
                     (cons (%composite-flash-line (car sel-frame) flash-msg w) (cdr sel-frame))
                     sel-frame
                   ) ;if
                 ) ;let*
               ) ;rendered-frame
               (input-base (+ transcript-height (length pending-lines) (length above-widget-lines))
               ) ;input-base
               (cur-pos
                 (if active-selector
                   (let ((pos (selector-position active-selector w)))
                     (cons (cadr pos) (+ input-base (car pos)))
                   ) ;let
                   (let* ((vp (editor-viewport ed w))
                          (above (caddr vp))
                          (pos (editor-display-position ed w))
                          (ed-y (+ input-base (if %pi-editor-top-border 1 0) (if (> above 0) 1 0)))
                         ) ;
                     (cons (cadr pos) (+ ed-y (car pos)))
                   ) ;let*
                 ) ;if
               ) ;cur-pos
              ) ;
          (%pi-app-dock-length-set! app (length dock-lines))
          (%pi-app-working-border-row-set! app
            (if (and (not active-selector)
                  (pi-queue-busy? q)
                  %pi-editor-top-border
                  (pair? ed-lines)
                ) ;and
              input-base
              #f
            ) ;if
          ) ;%pi-app-working-border-row-set!
          (values rendered-frame cur-pos)
        ) ;let*
      ) ;let*
    ) ;define

    (define* (pi-app-transcript-lines app (skip 0))
      (let* ((term (%pi-app-term app))
             (w (car (terminal-size term)))
             (children (container-children (%pi-app-chat app)))
            ) ;
        (%pi-split-lines (append-map (lambda (child) (component-render child w)) (drop children skip))
        ) ;%pi-split-lines
      ) ;let*
    ) ;define*

    (define (%pi-app-working-border-row app)
      (if
        (or (pi-app-active-selector app) (not (pi-queue-busy? (pi-app-queue app))))
        #f
        (let ((cached (pi-app-rendered-frame app)) (row (pi-app-working-border-row app)))
          (if (or (not cached) (not row))
            #f
            (let* ((frame (car cached)) (n (length frame)))
              (and (>= row 0) (< row n) row)
            ) ;let*
          ) ;if
        ) ;let
      ) ;if
    ) ;define

    (define (%pi-app-handle-resize! app)
      (when (alt-screen-resize-check! (pi-app-screen app))
        (pi-app-render! app)
      ) ;when
    ) ;define

    (define (pi-app-render! app)
      (let ((screen (pi-app-screen app)))
        (let-values (((frame cur-pos) (pi-app-frame-lines app)))
          (alt-screen-render! screen frame cur-pos)
          (%pi-app-rendered-frame-set! app (cons (alt-screen-lines screen) cur-pos))
        ) ;let-values
      ) ;let
    ) ;define

    (define (%pi-app-render-working-border! app)
      (if (pi-app-active-selector app)
        #f
        (let ((row (%pi-app-working-border-row app)) (cached (pi-app-rendered-frame app)))
          (if (or (not row) (not cached))
            #f
            (%render-working-border! app row (car cached) (cdr cached))
          ) ;if
        ) ;let
      ) ;if
    ) ;define

    (define (%render-working-border! app row frame cursor)
      (let* ((w (car (terminal-size (pi-app-term app))))
             (color (pi-thinking-border-color (pi-app-thinking-level app)))
             (new-line (working-border-line (pi-app-working app) w color))
             (new-frame (append (take frame row) (list new-line) (drop frame (+ row 1))))
             (screen (pi-app-screen app))
            ) ;
        (alt-screen-render! screen new-frame cursor)
        (%pi-app-rendered-frame-set! app (cons (alt-screen-lines screen) cursor))
        #t
      ) ;let*
    ) ;define

    (define (pi-app-scroll-up! app)
      (scroll-view-page-up! (pi-app-scroll-view app))
    ) ;define

    (define (pi-app-scroll-down! app)
      (scroll-view-page-down! (pi-app-scroll-view app))
    ) ;define

    (define (pi-app-scroll-line-up! app)
      (scroll-view-scroll-by! (pi-app-scroll-view app) -1)
    ) ;define

    (define (pi-app-scroll-line-down! app)
      (scroll-view-scroll-by! (pi-app-scroll-view app) 1)
    ) ;define

    (define (pi-app-scroll-top! app)
      (scroll-view-to-top! (pi-app-scroll-view app))
    ) ;define

    (define (pi-app-scroll-bottom! app)
      (%pi-app-scroll-hint-rect-set! app #f)
      (scroll-view-to-bottom! (pi-app-scroll-view app))
    ) ;define

  ) ;begin
) ;define-library
