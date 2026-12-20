;; Copyright (C) 2026 The Goldfish Scheme Authors. MIT License.
(define-library (gfcode view diff-list)
  (export own-number->string markdown-suffix? file-row file-window summary-line
    diff-title-line
  ) ;export
  (import (scheme base)
    (only (liii string) string-append string-length make-string string-ends?)
    (only (liii tui text-width) truncate-to-width display-width)
    (gfcode view diff)
    (gfcode view theme)
  ) ;import
  (begin
    (define (clamp lo hi x)
      (max lo (min hi x))
    ) ;define

    (define (own-number->string n)
      (let loop
        ((n n) (acc '()))
        (if (< n 10)
          (list->string
            (cons (integer->char (+ (char->integer #\0) n)) acc)
          ) ;list->string
          (loop (quotient n 10)
            (cons (integer->char (+ (char->integer #\0) (remainder n 10))) acc)
          ) ;loop
        ) ;if
      ) ;let
    ) ;define

    (define (markdown-suffix? path)
      (or (string-ends? path ".md")
        (string-ends? path ".markdown")
        (string-ends? path ".MD")
        (string-ends? path ".MARKDOWN")
      ) ;or
    ) ;define

    (define (file-row index path stats width selected?)
      (let* ((n (own-number->string index))
             (num
               (string-append
                 (make-string (max 0 (- 4 (string-length n))) #\space)
                 n
               ) ;string-append
             ) ;num
             (marker (if selected? (string-append %fg-accent "❯ ") "  "))
             (added (car stats))
             (removed (cadr stats))
             (total-chg (+ added removed))
             (path-str (or path "(unknown)"))
             (bar-w (clamp 0 12 (max 0 (- width 40))))
             (green-n (if (zero? total-chg) 0 (quotient (* bar-w added) total-chg)))
             (bar-text (%diff-stat-bar added removed bar-w))
             (bar (string-append %fg-added
                    (substring bar-text 0 green-n)
                    %fg-removed
                    (substring bar-text green-n)
                    %ansi-reset
                  ) ;string-append
             ) ;bar
             (left-w (+ 1 (display-width num) 1 2))
             (path-w (max 4 (- width left-w bar-w 1)))
             (path-cell (truncate-to-width path-str path-w))
             (path-padded
               (string-append path-cell
                 (make-string (max 0 (- path-w (display-width path-cell))) #\space)
               ) ;string-append
             ) ;path-padded
             (line (string-append " " num " " marker path-padded " " bar))
             (full
               (string-append (if selected? %fg-accent "")
                 line
                 (make-string (max 0 (- width (display-width line))) #\space)
                 (if selected? %ansi-reset "")
               ) ;string-append
             ) ;full
            ) ;
        (truncate-to-width full width)
      ) ;let*
    ) ;define

    (define (file-window selected total maxn)
      (let* ((maxn (min maxn total))
             (half (quotient maxn 2))
             (start (clamp 0 (max 0 (- total maxn)) (- selected half)))
             (end (min total (+ start maxn)))
            ) ;
        (values start end)
      ) ;let*
    ) ;define

    (define (summary-line file-stats width)
      (call-with-values (lambda () (%diff-summary file-stats))
        (lambda (files added removed)
          (let* ((text (format #f
                         " ~D file~a changed, ~D insertion~a, ~D deletion~a"
                         files
                         (if (= files 1) "" "s")
                         added
                         (if (= added 1) "" "s")
                         removed
                         (if (= removed 1) "" "s")
                       ) ;format
                 ) ;text
                 (line (string-append %fg-dim (truncate-to-width text width) %ansi-reset))
                ) ;
            line
          ) ;let*
        ) ;lambda
      ) ;call-with-values
    ) ;define

    (define (diff-title-line label path selected nfiles mode w)
      (let* ((sub (or path (format #f "file ~D" (+ selected 1))))
             (hint (if (eq? mode 'file) "v diff  q quit" "v view  q quit"))
             (prefix (if (eq? mode 'file) " File: " " "))
             (full (string-append prefix
                     label
                     "  "
                     sub
                     "  "
                     (own-number->string (+ selected 1))
                     "/"
                     (own-number->string nfiles)
                     "  ↑↓ files  j/k scroll  "
                     hint
                   ) ;string-append
             ) ;full
             (trimmed (truncate-to-width full w))
             (line (string-append %fg-accent "\x1b;[1m" trimmed %ansi-reset))
            ) ;
        (string-append line (make-string (max 0 (- w (display-width line))) #\space))
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
