(define-library (gfcode code-review preview)
  (export pi-review-preview)
  (import (scheme base)
    (liii list)
    (liii string)
    (liii pi ai abort)
    (gfcode code-review parse)
    (gfcode code-review format)
  ) ;import
  (begin
    (define %menu-options
      '((escape-hint . "Esc back") (escape-no-abort . #t) (timeout . #f))
    ) ;define

    (define %editor-options
      '((escape-hint . "Esc back") (escape-no-abort . #t) (timeout . #f))
    ) ;define

    (define (%call-ui-optional ui key title value options)
      (let ((ar (catch #t (lambda () (arity ui)) (lambda args #f))))
        (if (and (pair? ar) (> (cdr ar) 3))
          (ui key title value options)
          (ui key title value)
        ) ;if
      ) ;let
    ) ;define

    (define (%scope items label levels)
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

    (define (%high-priority-options items)
      (let* ((critical (%scope items "修复 Critical" '("CRITICAL")))
             (high (%scope items "修复 High" '("HIGH")))
             (both (%scope items "修复 Critical + High" '("CRITICAL" "HIGH")))
            ) ;
        (cond ((and critical high)
               (list both (cons "不修复，结束审阅" 'skip) critical)
              ) ;
              (critical (list critical (cons "不修复，结束审阅" 'skip)))
              (high (list high (cons "不修复，结束审阅" 'skip)))
              (else (list (cons "不修复，结束审阅" 'skip)))
        ) ;cond
      ) ;let*
    ) ;define

    (define (%normal-options items)
      (if (null? items)
        (list (cons "结束审阅" 'skip) (cons "重新审阅" 'retry))
        (filter pair?
          (append (%high-priority-options items)
            (list (%scope items "修复所有问题" PI_REVIEW_SEVERITIES)
              (cons "自定义修复" 'custom)
              (cons "切换到 /review --auto 自动修复高优问题" 'auto)
            ) ;list
          ) ;append
        ) ;filter
      ) ;if
    ) ;define

    (define (%error-options items)
      (list (cons "结束审阅" 'skip) (cons "重新审阅" 'retry))
    ) ;define

    (define (%options items parse-error?)
      (if parse-error? (%error-options items) (%normal-options items))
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
                (%call-ui-optional ui
                  'editor
                  (string-append prefix
                    "输入问题编号 (1-"
                    (number->string (length items))
                    ")，例如 1,3,5-7"
                  ) ;string-append
                  ""
                  %editor-options
                ) ;%call-ui-optional
              ) ;text
             ) ;
          (if (string? text)
            (or (parse text) (retry "编号无效，请重新输入。"))
            'back
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (%select items ui parse-error?)
      (let ((options (%options items parse-error?)))
        (let menu
          ()
          (let* ((choice (%call-ui-optional ui
                           'select
                           "选择如何处理审阅结果"
                           (map car options)
                           %menu-options
                         ) ;%call-ui-optional
                 ) ;choice
                 (entry (and choice (assoc choice options)))
                ) ;
            (cond ((not entry) 'back)
                  ((eq? (cdr entry) 'auto) 'auto)
                  ((eq? (cdr entry) 'retry) 'retry)
                  ((eq? (cdr entry) 'skip) 'skip)
                  ((eq? (cdr entry) 'custom)
                   (let ((res (%custom items ui)))
                     (if (eq? res 'back) (menu) (or res (menu)))
                   ) ;let
                  ) ;
                  (else (cdr entry))
            ) ;cond
          ) ;let*
        ) ;let
      ) ;let
    ) ;define

    (define (pi-review-preview findings ui)
      (let* ((items (pi-review-numbered-findings findings))
             (lines (string-split (pi-review-markdown items) "\n"))
             (parse-error?
               (or (null? items)
                 (any (lambda (f) (equal? (pi-review-finding-category f) "parse-error"))
                   findings
                 ) ;any
               ) ;or
             ) ;parse-error?
             (title (if (null? items)
                      "Code Review · Enter 选择操作"
                      (if parse-error?
                        "Code Review · Enter 选择操作"
                        "Code Review · Enter 选择修复"
                      ) ;if
                    ) ;if
             ) ;title
            ) ;
        (let preview
          ()
          (catch #t
            (lambda ()
              (and (%call-ui-optional ui 'preview title lines '((timeout . #f)))
                (let ((picked (%select items ui parse-error?)))
                  (cond ((eq? picked 'skip) #f)
                        ((eq? picked 'back) (if (pi-aborted?) #f (preview)))
                        ((eq? picked 'retry) (if (pi-aborted?) #f 'rerun-review))
                        ((eq? picked 'auto) '(auto))
                        ((and (list? picked) (pair? picked) (pair? (car picked))) picked)
                        (else (if (pi-aborted?) #f (preview)))
                  ) ;cond
                ) ;let
              ) ;and
            ) ;lambda
            (lambda (tag . args)
              (if (eq? tag 'extension-ui-cancelled) #f (apply error tag args))
            ) ;lambda
          ) ;catch
        ) ;let
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
