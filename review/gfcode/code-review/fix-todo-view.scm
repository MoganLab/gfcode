(define-library (gfcode code-review fix-todo-view)
  (export review-fix-todo-compact-lines review-fix-todo-snapshot
    review-fix-todo-status-text review-fix-todo-summary review-fix-todo-render!
    review-fix-todo-clear!
  ) ;export
  (import (scheme base)
    (liii pi code core extensions)
    (gfcode code-review fix-state)
    (gfcode view todo)
    (gfcode view todo-item)
  ) ;import
  (begin
    (define %widget-title "review-fix")
    (define %snapshot-widget-title "todos-snapshot")
    (define %status-title "review-fix")
    (define %placement-options '((placement . aboveEditor)))

    (define (%ui ctx)
      (let ((entry (and (extension-context? ctx) (assq 'ui (extension-context-extra ctx))))
           ) ;
        (and entry (procedure? (cdr entry)) (cdr entry))
      ) ;let
    ) ;define

    (define (%todo-items state)
      (map review-fix-entry-todo (review-fix-state-items state))
    ) ;define

    (define (%status-count label state)
      (let loop
        ((items (%todo-items state)) (n 0))
        (cond ((null? items) n)
              ((eq? (todo-item-status (car items)) label) (loop (cdr items) (+ n 1)))
              (else (loop (cdr items) n))
        ) ;cond
      ) ;let
    ) ;define

    (define (review-fix-todo-compact-lines state width)
      (todo-compact-lines (%todo-items state) width)
    ) ;define

    (define (review-fix-todo-snapshot state)
      (map
        (lambda (item)
          (list (cons 'id (todo-item-id item))
            (cons 'title (todo-item-title item))
            (cons 'status (todo-item-status item))
            (cons 'severity (todo-item-severity item))
            (cons 'location (todo-item-location item))
            (cons 'description (todo-item-description item))
          ) ;list
        ) ;lambda
        (%todo-items state)
      ) ;map
    ) ;define

    (define (review-fix-todo-status-text state)
      (string-append "🔧 Fix "
        (number->string (review-fix-state-fixed-count state))
        "/"
        (number->string (review-fix-state-total state))
      ) ;string-append
    ) ;define

    (define (review-fix-todo-summary state)
      (string-append "Fix finished: "
        (number->string (review-fix-state-fixed-count state))
        "/"
        (number->string (review-fix-state-total state))
        " fixed, "
        (number->string (%status-count 'skipped state))
        " skipped, "
        (number->string (%status-count 'failed state))
        " failed, "
        (number->string (%status-count 'unconfirmed state))
        " unconfirmed."
      ) ;string-append
    ) ;define

    (define (review-fix-todo-render! ctx state)
      (let ((ui (%ui ctx)))
        (when ui
          (ui 'widget
            %widget-title
            (review-fix-todo-compact-lines state 120)
            %placement-options
          ) ;ui
          (ui 'widget %snapshot-widget-title (review-fix-todo-snapshot state))
          (ui 'status %status-title (review-fix-todo-status-text state))
        ) ;when
      ) ;let
      #t
    ) ;define

    (define (review-fix-todo-clear! ctx)
      (let ((ui (%ui ctx)))
        (when ui
          (ui 'widget %widget-title #f)
          (ui 'widget %snapshot-widget-title #f)
          (ui 'status %status-title #f)
        ) ;when
      ) ;let
      #t
    ) ;define
  ) ;begin
) ;define-library
