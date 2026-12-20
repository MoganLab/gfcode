(define-library (gfcode view diff)
  (export %highlight-diff-lines)
  (import (scheme base)
    (only (liii string) string-starts? string-replace)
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
  ) ;begin
) ;define-library
