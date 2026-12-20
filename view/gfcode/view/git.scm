(define-library (gfcode view git)
  (export read-git-diff)
  (import (scheme base)
    (only (liii string) string-trim-right)
    (only (liii subprocess run) %run-values)
    (only (liii pi code utils shell) sanitize-display-text)
  ) ;import
  (begin
    (define* (read-git-diff ref (cwd #f))
      (let-values (((out err status)
                    (%run-values (list "git" "--no-optional-locks" "diff"
                                   "--no-color" "--no-ext-diff" "--no-textconv"
                                   "--end-of-options" ref "--"
                                 ) ;list
                      :cwd   cwd
                      :stdin 'null
                    ) ;%run-values
                   ) ;
                  ) ;
        (cond ((zero? status) (values out #f))
              ((string=? err "") (values #f (format #f "git diff failed (exit ~D)" status)))
              (else
                (values #f
                  (string-append "git diff: " (string-trim-right (sanitize-display-text err)))
                ) ;values
              ) ;else
        ) ;cond
      ) ;let-values
    ) ;define*
  ) ;begin
) ;define-library
