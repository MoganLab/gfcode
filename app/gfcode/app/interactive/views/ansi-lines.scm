;; Copyright (C) 2026 The Goldfish Scheme Authors. MIT License.
(define-library (gfcode app interactive views ansi-lines)
  (export %diff-theme-revision %diff-rows? %diff-visual-lines %diff-card-rows
    %markdown-rows? %markdown-visual-lines
  ) ;export
  (import (scheme base)
    (liii list)
    (liii string)
    (liii tui text-width)
    (gfcode view ansi-lines)
    (gfcode app interactive views theme)
    (gfcode app interactive views highlight-view)
  ) ;import
  (begin
    (define %diff-theme-revision 4)
    (define (%diff-card-rows view expanded? width bg)
      (and (%highlight-lines view)
        (catch #t
          (lambda ()
            (cons (apply-card-bg "" width bg %fg-output)
              (map (lambda (line) (apply-card-bg (string-append " " line) width bg %fg-output))
                (%diff-visual-lines (%highlight-lines view) expanded? (max 1 (- width 2)))
              ) ;map
            ) ;cons
          ) ;lambda
          (lambda args (%highlight-finish! view #f) #f)
        ) ;catch
      ) ;and
    ) ;define

    (define (%diff-visual-lines rows expanded? width)
      (let* ((hidden
               (if expanded? 0 (max 0 (- (length rows) 10)))
             ) ;hidden
             (shown (map %diff-ansi-row (if (> hidden 0) (take rows 10) rows)))
            ) ;
        (wrap-text
          (string-join
            (if (zero? hidden)
              shown
              (append shown
                (list (string-append "... (" (number->string hidden) " more lines, ctrl+o to expand)")
                ) ;list
              ) ;append
            ) ;if
            "\n"
          ) ;string-join
          width
        ) ;wrap-text
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
