;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive views thinking)
  (export make-thinking-card thinking-card-append-line!
    thinking-card-set-hidden! thinking-card-toggle-hidden! thinking-card?
    thinking-card-component?
  ) ;export
  (import (scheme base)
    (liii list)
    (liii tui component)
    (liii tui mouse)
    (gfcode app interactive views cache)
    (gfcode app interactive views theme)
    (gfcode app interactive views wrap)
    (liii pi code utils shell)
  ) ;import
  (begin

    (define-record-type <thinking-card>
      (%make-thinking-card lines hidden render-cache)
      thinking-card?
      (lines %thinking-card-lines %thinking-card-lines-set!)
      (hidden %thinking-card-hidden %thinking-card-hidden-set!)
      (render-cache %thinking-card-render-cache)
    ) ;define-record-type

    (define %thinking-hidden-label "Thinking...")

    (define (%render-thinking-card st width)
      (%cached-render (%thinking-card-render-cache st)
        (list (%thinking-card-lines st) width (%thinking-card-hidden st))
        (lambda ()
          (if (<= width 0)
            '()
            (if (%thinking-card-hidden st)
              (list (string-append %fg-thinking %italic " " %thinking-hidden-label %ansi-reset)
                ""
              ) ;list
              (append
                (append-map
                  (lambda (line)
                    (%card-body-lines line
                      width
                      1
                      0
                      (lambda (seg) (list (string-append %fg-thinking %italic " " seg %ansi-reset)))
                    ) ;%card-body-lines
                  ) ;lambda
                  (%thinking-card-lines st)
                ) ;append-map
                (list "")
              ) ;append
            ) ;if
          ) ;if
        ) ;lambda
      ) ;%cached-render
    ) ;define

    (define* (make-thinking-card first-line (hidden #f))
      (let* ((st (%make-thinking-card (list (sanitize-display-text first-line))
                   (and hidden #t)
                   (%make-render-cache #f '())
                 ) ;%make-thinking-card
             ) ;st
             (card
               (make-component
                 :render (lambda (self width) (%render-thinking-card st width))
                 :handle-mouse
                 (lambda (self ev)
                   (if (and (mouse-event-click? ev) (eq? (mouse-event-button ev) 'left))
                     (begin
                       (%thinking-card-hidden-set! st (not (%thinking-card-hidden st)))
                       #t
                     ) ;begin
                     #f
                   ) ;if
                 ) ;lambda
               ) ;make-component
             ) ;card
            ) ;
        (component-data-set! card st)
        card
      ) ;let*
    ) ;define*

    (define (thinking-card-append-line! card line)
      (let ((st (component-data card)))
        (%thinking-card-lines-set! st
          (append (%thinking-card-lines st) (list (sanitize-display-text line)))
        ) ;%thinking-card-lines-set!
      ) ;let
    ) ;define

    (define (thinking-card-toggle-hidden! card)
      (let ((st (component-data card)))
        (%thinking-card-hidden-set! st (not (%thinking-card-hidden st)))
      ) ;let
    ) ;define

    (define (thinking-card-set-hidden! card hidden)
      (%thinking-card-hidden-set! (component-data card) (and hidden #t))
    ) ;define

    (define (thinking-card-component? obj)
      (and (component? obj) (thinking-card? (component-data obj)))
    ) ;define

  ) ;begin
) ;define-library
