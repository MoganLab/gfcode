;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode code-review auto-fix)
  (import (scheme base)
    (liii list)
    (liii string)
    (liii pi code cli args query)
    (gfcode code-review parse)
    (gfcode code-review format)
  ) ;import
  (export PI_REVIEW_MAX_AUTO_FIXES
    pi-review-auto-selection
    pi-review-auto-limit-notice
  ) ;export
  (begin

    (define PI_REVIEW_MAX_AUTO_FIXES 5)

    (define (pi-review-auto-selection findings)
      (let ((items (pi-review-numbered-findings findings)))
        (if
          (or (null? items)
            (any (lambda (f) (equal? (pi-review-finding-category f) "parse-error"))
              findings
            ) ;any
          ) ;or
          #f
          (let ((selected
                  (filter
                    (lambda (item)
                      (member (pi-review-finding-severity (cdr item)) '("CRITICAL"
                                                                        "HIGH"))
                    ) ;lambda
                    items
                  ) ;filter
                ) ;selected
               ) ;
            (and (pair? selected) selected)
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (pi-review-auto-limit-notice count)
      (string-append "Auto-fix reached the maximum of "
        (number->string count)
        " fix rounds. Remaining CRITICAL/HIGH findings are reported above and will not be fixed automatically."
      ) ;string-append
    ) ;define

  ) ;begin
) ;define-library
