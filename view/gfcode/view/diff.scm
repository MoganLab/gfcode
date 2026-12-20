;; Copyright (C) 2026 The Goldfish Scheme Authors. MIT License.
(define-library (gfcode view diff)
  (export %highlight-diff-lines %split-diff-by-file %diff-file-path
    %diff-file-stats %diff-summary %diff-stat-bar
  ) ;export
  (import (scheme base)
    (only (liii string) string-starts? string-replace string-contains?)
    (only (liii pi code utils shell) sanitize-display-text)
    (gfcode view theme)
  ) ;import
  (begin
    (define (line-color line in-hunk?)
      (cond ((string-starts? line "diff ") %fg-accent)
            ((string-starts? line "@@") %fg-accent)
            ((and (not in-hunk?)
               (or (string-starts? line "--- ") (string-starts? line "+++ "))
             ) ;and
             %fg-warning
            ) ;
            ((string-starts? line "+") %fg-added)
            ((string-starts? line "-") %fg-removed)
            ((string-starts? line " ") %fg-output)
            (else %fg-dim)
      ) ;cond
    ) ;define

    (define (%highlight-diff-lines lines)
      (let loop
        ((rest lines) (in-hunk? #f) (out '()))
        (if (null? rest)
          (reverse out)
          (let* ((clean (sanitize-display-text (car rest)))
                 (line (string-replace (string-replace clean "\r" "") "\t" "   "))
                 (color (line-color line in-hunk?))
                 (styled (if (string=? line "") "" (string-append color line %fg-reset)))
                ) ;
            (loop (cdr rest)
              (cond ((string-starts? line "diff ") #f)
                    ((string-starts? line "@@") #t)
                    (else in-hunk?)
              ) ;cond
              (cons styled out)
            ) ;loop
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (diff-header? line)
      (string-starts? line "diff --git ")
    ) ;define

    (define (%split-diff-by-file lines)
      (let loop
        ((rest lines) (current '()) (files '()) (seen-header? #f))
        (cond
         ((null? rest)
          (let ((group (reverse current)))
            (if (null? group) (reverse files) (reverse (cons group files)))
          ) ;let
         ) ;
         ((and seen-header? (diff-header? (car rest)))
          (loop (cdr rest) (list (car rest)) (cons (reverse current) files) #t)
         ) ;
         (else
           (loop (cdr rest)
             (cons (car rest) current)
             files
             (or seen-header? (diff-header? (car rest)))
           ) ;loop
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (%diff-file-path lines)
      (define (after-prefix line prefix)
        (and (string-starts? line prefix) (substring line (string-length prefix)))
      ) ;define
      (define (b-path line)
        (cond ((after-prefix line "+++ b/") => (lambda (s) s))
              ((after-prefix line "+++ ")
               (if (string=? line "+++ /dev/null") #f (substring line 4))
              ) ;
              (else #f)
        ) ;cond
      ) ;define
      (let loop
        ((rest lines))
        (cond ((null? rest) #f)
              ((b-path (car rest)) => (lambda (p) p))
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%diff-file-stats lines)
      (let loop
        ((rest lines) (in-hunk? #f) (added 0) (removed 0) (binary? #f))
        (cond ((null? rest) (values added removed binary?))
              ((string-starts? (car rest) "Binary files ")
               (loop (cdr rest) #f added removed #t)
              ) ;
              ((string-starts? (car rest) "diff ") (loop (cdr rest) #f added removed binary?))
              ((string-starts? (car rest) "@@") (loop (cdr rest) #t added removed binary?))
              ((and in-hunk?
                 (string-starts? (car rest) "+")
                 (not (string-starts? (car rest) "+++"))
               ) ;and
               (loop (cdr rest) in-hunk? (+ added 1) removed binary?)
              ) ;
              ((and in-hunk?
                 (string-starts? (car rest) "-")
                 (not (string-starts? (car rest) "---"))
               ) ;and
               (loop (cdr rest) in-hunk? added (+ removed 1) binary?)
              ) ;
              (else (loop (cdr rest) in-hunk? added removed binary?))
        ) ;cond
      ) ;let
    ) ;define

    (define (%diff-summary file-stats)
      (let loop
        ((rest file-stats) (files 0) (added 0) (removed 0))
        (if (null? rest)
          (values files added removed)
          (let ((entry (car rest)))
            (loop (cdr rest) (+ files 1) (+ added (car entry)) (+ removed (cadr entry)))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%diff-stat-bar added removed width)
      (let* ((total (+ added removed))
             (w (max 0 (exact (floor width))))
             (green
               (if (zero? total) 0 (max 0 (min w (quotient (* w added) total))))
             ) ;green
             (red (if (zero? total) 0 (- w green)))
             (bar (string-append (make-string green #\+) (make-string red #\-)))
             (pad
               (string-append bar (make-string (max 0 (- w (string-length bar))) #\space))
             ) ;pad
            ) ;
        (if (<= (string-length pad) w) pad (substring pad 0 w))
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
