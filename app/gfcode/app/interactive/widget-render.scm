;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; Widget 行渲染辅助：按宽度拆分、限高与截断。
;; 对齐上游每个字符串 Widget 最多 10 行正文，超出追加截断提示；
;; 渲染层再按终端剩余高度进一步收缩。
(define-library (gfcode app interactive widget-render)
  (export widget-visible-lines widgets-visible-lines %pi-widget-max-lines
    flat-line-list %pi-scroll-hint-line fit-status-lines
  ) ;export
  (import (scheme base)
    (liii list)
    (only (liii string) string-contains? string-split string-ends? string-position)
    (only (liii tui text-width) display-width truncate-to-width strip-ansi)
    (gfcode app interactive views theme)
  ) ;import
  (begin

    (define %pi-widget-max-lines 10)
    (define %pi-widget-trunc-hint "... (widget truncated)")

    (define (widget-visible-lines lines w)
      (let* ((split
               (append-map (lambda (item)
                             (if (string-contains? item "\n") (string-split item "\n") (list item))
                           ) ;lambda
                 lines
               ) ;append-map
             ) ;split
             (safe (map (lambda (line) (truncate-to-width line w)) split))
            ) ;
        (if (<= (length safe) %pi-widget-max-lines)
          safe
          (append (take safe %pi-widget-max-lines)
            (list (string-append %fg-dim (truncate-to-width %pi-widget-trunc-hint w) %ansi-reset)
            ) ;list
          ) ;append
        ) ;if
      ) ;let*
    ) ;define

    (define (widgets-visible-lines widget-line-lists w)
      (append-map (lambda (lines) (widget-visible-lines lines w)) widget-line-lists)
    ) ;define

    (define (flat-line-list items)
      (append-map (lambda (p) (if (list? p) p (list p))) items)
    ) ;define

    (define %plan-quit-hint " · /plan --quit: exit plan mode")
    (define %review-hint-auto " · /review: switch to manual")
    (define %review-hint-manual " · /review --auto: switch to auto")

    (define (fit-plan-mode-status line w)
      (cond
       ((or (<= w 0) (<= (display-width line) w)) line)
       ((not (string-ends? line %ansi-reset)) line)
       (else
         (let* ((body (substring line 0 (- (string-length line) (string-length %ansi-reset))))
                (pos (string-position %plan-quit-hint body))
               ) ;
           (if pos (string-append (substring body 0 pos) %ansi-reset) line)
         ) ;let*
       ) ;else
      ) ;cond
    ) ;define

    (define (fit-review-mode-status line w)
      (cond
       ((or (<= w 0) (<= (display-width line) w)) line)
       ((not (string-ends? line %ansi-reset)) line)
       (else
         (let* ((body (substring line 0 (- (string-length line) (string-length %ansi-reset)))))
           (cond
            ((string-position %review-hint-auto body)
             =>
             (lambda (pos) (string-append (substring body 0 pos) %ansi-reset))
            ) ;
            ((string-position %review-hint-manual body)
             =>
             (lambda (pos) (string-append (substring body 0 pos) %ansi-reset))
            ) ;
            (else line)
           ) ;cond
         ) ;let*
       ) ;else
      ) ;cond
    ) ;define

    (define (fit-status-lines lines w)
      (map (lambda (line) (fit-review-mode-status (fit-plan-mode-status line w) w))
        lines
      ) ;map
    ) ;define

    (define (%pi-scroll-hint-line width)
      (let* ((label " ↓ Jump to latest message · Ctrl+End ")
             (label-w (display-width label))
            ) ;
        (if (<= width label-w)
          (let* ((cut (truncate-to-width label (max 0 width) ""))
                 (cut-w (display-width cut))
                 (pad (make-string (max 0 (- width cut-w)) #\space))
                ) ;
            (string-append %bg-pending %fg-title cut %ansi-reset pad)
          ) ;let*
          (let* ((left-pad (max 0 (quotient (- width label-w) 2)))
                 (right-pad (max 0 (- width (+ left-pad label-w))))
                ) ;
            (string-append (make-string left-pad #\space)
              %bg-pending
              %fg-title
              label
              %ansi-reset
              (make-string right-pad #\space)
            ) ;string-append
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
