(define-library (gfcode code-review preview)
  (export pi-review-preview)
  (import (scheme base)
    (liii list)
    (liii string)
    (gfcode code-review parse)
    (gfcode code-review format)
  ) ;import
  (begin
    (define (%options items)
      (define (scope label levels)
        (let ((matches
                (filter
                  (lambda (item) (member (pi-review-finding-severity (cdr item)) levels))
                  items
                ) ;filter
              ) ;matches
             ) ;
          (and (pair? matches)
            (cons (string-append label " (" (number->string (length matches)) ")") matches)
          ) ;and
        ) ;let
      ) ;define
      (filter pair?
        (list (scope "修复 Critical" '("CRITICAL"))
          (scope "修复 Critical + High" '("CRITICAL" "HIGH"))
          (scope "修复所有问题" PI_REVIEW_SEVERITIES)
          (cons "自定义修复" 'custom)
          (cons "切换到 /review --auto 自动修复高优问题" 'auto)
        ) ;list
      ) ;filter
    ) ;define

    (define (%id text limit)
      (let ((s (string-trim-both text)))
        (and (not (string-null? s))
          (every (lambda (c) (char<=? #\0 c #\9)) (string->list s))
          (let ((n (string->number s)))
            (and n (exact-integer? n) (<= 1 n limit) n)
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    (define (%interval token limit)
      (let* ((parts (string-split token "-"))
             (start (%id (car parts) limit))
             (end
               (case (length parts)
                     ((1) start)
                     ((2) (%id (cadr parts) limit))
                     (else #f)
               ) ;case
             ) ;end
            ) ;
        (and start end (<= start end) (cons start end))
      ) ;let*
    ) ;define

    (define (%custom items ui)
      (define (parse text)
        (let ((ranges
                (map (lambda (s) (%interval s (length items))) (string-split text ","))
              ) ;ranges
             ) ;
          (and (pair? ranges)
            (every pair? ranges)
            (filter
              (lambda (item) (any (lambda (r) (<= (car r) (car item) (cdr r))) ranges))
              items
            ) ;filter
          ) ;and
        ) ;let
      ) ;define
      (let retry
        ((prefix ""))
        (let ((text
                (ui 'editor
                  (string-append prefix
                    "输入问题编号 (1-"
                    (number->string (length items))
                    ")，例如 1,3,5-7"
                  ) ;string-append
                  ""
                ) ;ui
              ) ;text
             ) ;
          (and (string? text)
            (or (parse text) (retry "编号无效，请重新输入。"))
          ) ;and
        ) ;let
      ) ;let
    ) ;define

    (define (%select items ui)
      (let ((options (%options items)))
        (let menu
          ()
          (let* ((choice (ui 'select "选择需要修复的问题" (map car options)))
                 (entry (and choice (assoc choice options)))
                ) ;
            (cond ((not entry) #f)
                  ((eq? (cdr entry) 'auto) (list 'auto))
                  ((eq? (cdr entry) 'custom) (or (%custom items ui) (menu)))
                  (else (cdr entry))
            ) ;cond
          ) ;let*
        ) ;let
      ) ;let
    ) ;define

    (define (pi-review-preview findings ui)
      (let* ((items (pi-review-numbered-findings findings))
             (lines (string-split (pi-review-markdown items) "\n"))
             (fixable?
               (and (pair? items)
                 (not
                   (any (lambda (f) (equal? (pi-review-finding-category f) "parse-error"))
                     findings
                   ) ;any
                 ) ;not
               ) ;and
             ) ;fixable?
             (title (if fixable? "Code Review · Enter 选择修复" "Code Review"))
            ) ;
        (let preview
          ()
          (and (ui 'preview title lines) fixable? (or (%select items ui) (preview)))
        ) ;let
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
