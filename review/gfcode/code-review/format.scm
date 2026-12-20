;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode code-review format)
  (import (scheme base) (liii string) (liii list) (gfcode code-review parse))
  (export pi-format-review-findings
    pi-review-numbered-findings
    pi-review-markdown
  ) ;export
  (begin

    (define (%sorted findings)
      (append-map
        (lambda (severity)
          (filter (lambda (f) (equal? severity (pi-review-finding-severity f))) findings)
        ) ;lambda
        PI_REVIEW_SEVERITIES
      ) ;append-map
    ) ;define

    (define (pi-review-numbered-findings findings)
      (map cons (iota (length findings) 1) (%sorted findings))
    ) ;define

    (define (%label severity)
      (list-ref '("Critical" "High" "Medium" "Info")
        (list-index (lambda (s) (equal? s severity)) PI_REVIEW_SEVERITIES)
      ) ;list-ref
    ) ;define

    (define (%detail item)
      (let* ((f (cdr item)) (suggestion (pi-review-finding-suggestion f)))
        (string-append "## #"
          (number->string (car item))
          " "
          (%label (pi-review-finding-severity f))
          " · `"
          (%format-location f)
          "`\n\n"
          "**"
          (pi-review-finding-category f)
          "**: "
          (pi-review-finding-message f)
          (if (and suggestion (not (string-null? suggestion)))
            (string-append "\n\n**建议：** " suggestion)
            ""
          ) ;if
        ) ;string-append
      ) ;let*
    ) ;define

    (define (pi-review-markdown numbered)
      (define (summary severity)
        (string-append (%label severity)
          ": "
          (number->string (%count-severity (map cdr numbered) severity))
        ) ;string-append
      ) ;define
      (if (null? numbered)
        "# Code Review\n\n未发现问题。"
        (string-append "# Code Review · 共 "
          (number->string (length numbered))
          " 个问题\n\n"
          (string-join (map summary PI_REVIEW_SEVERITIES) " · ")
          "\n\n"
          (string-join (map %detail numbered) "\n\n")
        ) ;string-append
      ) ;if
    ) ;define

    (define (%format-location finding)
      (let ((file (pi-review-finding-file finding))
            (line (pi-review-finding-line finding))
           ) ;
        (if line (string-append file ":" (number->string line)) file)
      ) ;let
    ) ;define

    (define (%format-finding finding)
      (let* ((suggestion (pi-review-finding-suggestion finding))
             (line (string-append "- **"
                     (pi-review-finding-severity finding)
                     "** ["
                     (pi-review-finding-category finding)
                     "] "
                     (%format-location finding)
                     ": "
                     (pi-review-finding-message finding)
                   ) ;string-append
             ) ;line
            ) ;
        (if suggestion (string-append line "\n  Suggestion: " suggestion) line)
      ) ;let*
    ) ;define

    (define (%count-severity findings severity)
      (count (lambda (f) (string=? (pi-review-finding-severity f) severity)) findings)
    ) ;define

    (define (%summary findings)
      (string-join
        (filter (lambda (s) (not (string-null? s)))
          (map
            (lambda (severity)
              (let ((n (%count-severity findings severity)))
                (if (= n 0) "" (string-append (number->string n) " " severity))
              ) ;let
            ) ;lambda
            PI_REVIEW_SEVERITIES
          ) ;map
        ) ;filter
        ", "
      ) ;string-join
    ) ;define

    (define (pi-format-review-findings findings)
      (if (null? findings)
        "Code review complete: no issues found. Code looks clean."
        (string-append "## Code Review Findings ("
          (%summary findings)
          ")\n\n"
          (string-join (map %format-finding (%sorted findings)) "\n")
        ) ;string-append
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
