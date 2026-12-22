;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode code-review fix-state)
  (export make-review-fix-state review-fix-state? review-fix-state-items
    review-fix-state-ref review-fix-state-total review-fix-state-fixed-count
    review-fix-entry? review-fix-entry-id review-fix-entry-finding
    review-fix-entry-todo review-fix-parse-progress review-fix-progress?
    review-fix-progress-id review-fix-progress-action review-fix-state-apply
    review-fix-state-apply-text review-fix-state-finish review-fix-state-abort
  ) ;export
  (import (scheme base)
    (only (liii string) string-position string-null? string-trim-both)
    (gfcode code-review parse)
    (gfcode view todo-item)
  ) ;import
  (begin

    (define %severity-labels
      '(("CRITICAL" . "Critical")
        ("HIGH" . "High")
        ("MEDIUM" . "Medium")
        ("INFO" . "Info"))
    ) ;define

    (define %action-table
      '(("START" . start)
        ("FIXED" . fixed)
        ("SKIPPED" . skipped)
        ("FAILED" . failed))
    ) ;define

    (define (fail kind msg . args)
      (apply error kind msg args)
    ) ;define

    (define (severity-label severity)
      (let ((p (assoc severity %severity-labels)))
        (if p (cdr p) #f)
      ) ;let
    ) ;define

    (define (format-location finding)
      (let ((file (pi-review-finding-file finding))
            (line (pi-review-finding-line finding))
           ) ;
        (if (and (string? file) (not (string-null? file)))
          (if line (string-append file ":" (number->string line)) file)
          #f
        ) ;if
      ) ;let
    ) ;define

    (define (entry-title finding)
      (let ((category (pi-review-finding-category finding))
            (message (pi-review-finding-message finding))
           ) ;
        (cond
         ((and (string? category) (not (string-null? (string-trim-both category))))
          category
         ) ;
         ((and (string? message) (not (string-null? (string-trim-both message))))
          message
         ) ;
         (else "Code Review")
        ) ;cond
      ) ;let
    ) ;define

    (define (entry-description finding)
      (let ((message (pi-review-finding-message finding)))
        (if (and (string? message) (not (string-null? message))) message #f)
      ) ;let
    ) ;define

    (define (finding->todo-item id finding)
      (make-todo-item id
        (entry-title finding)
        'pending
        (severity-label (pi-review-finding-severity finding))
        (format-location finding)
        (entry-description finding)
      ) ;make-todo-item
    ) ;define

    (define-record-type <review-fix-entry>
      (%make-review-fix-entry id finding todo)
      review-fix-entry?
      (id review-fix-entry-id)
      (finding review-fix-entry-finding)
      (todo review-fix-entry-todo)
    ) ;define-record-type

    (define (copy-entry-with-status entry status)
      (let* ((old (review-fix-entry-todo entry))
             (new-todo (make-todo-item (todo-item-id old)
                         (todo-item-title old)
                         status
                         (todo-item-severity old)
                         (todo-item-location old)
                         (todo-item-description old)
                       ) ;make-todo-item
             ) ;new-todo
            ) ;
        (%make-review-fix-entry (review-fix-entry-id entry)
          (review-fix-entry-finding entry)
          new-todo
        ) ;%make-review-fix-entry
      ) ;let*
    ) ;define

    (define-record-type <review-fix-state>
      (%make-review-fix-state items)
      review-fix-state?
      (items review-fix-state-items)
    ) ;define-record-type

    (define (make-review-fix-state selected)
      (unless (list? selected)
        (fail 'type-error "make-review-fix-state: selected must be a list" selected)
      ) ;unless
      (%make-review-fix-state
        (map
          (lambda (item)
            (let ((id (car item)) (finding (cdr item)))
              (unless (and (exact-integer? id) (positive? id))
                (fail 'value-error "make-review-fix-state: id must be a positive integer" id)
              ) ;unless
              (unless (pi-review-finding? finding)
                (fail 'type-error
                  "make-review-fix-state: cdr must be a pi-review-finding"
                  finding
                ) ;fail
              ) ;unless
              (%make-review-fix-entry id finding (finding->todo-item id finding))
            ) ;let
          ) ;lambda
          selected
        ) ;map
      ) ;%make-review-fix-state
    ) ;define

    (define (review-fix-state-ref state id)
      (unless (exact-integer? id)
        (fail 'type-error "review-fix-state-ref: id must be an integer" id)
      ) ;unless
      (let loop
        ((xs (review-fix-state-items state)))
        (cond ((null? xs) #f)
              ((= (review-fix-entry-id (car xs)) id) (car xs))
              (else (loop (cdr xs)))
        ) ;cond
      ) ;let
    ) ;define

    (define (review-fix-state-total state)
      (length (review-fix-state-items state))
    ) ;define

    (define (review-fix-state-fixed-count state)
      (let loop
        ((xs (review-fix-state-items state)) (n 0))
        (if (null? xs)
          n
          (let ((status (todo-item-status (review-fix-entry-todo (car xs)))))
            (loop (cdr xs) (if (eq? status 'done) (+ n 1) n))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define-record-type <review-fix-progress>
      (%make-review-fix-progress id action)
      review-fix-progress?
      (id review-fix-progress-id)
      (action review-fix-progress-action)
    ) ;define-record-type

    (define (action? x)
      (and (memq x '(start fixed skipped failed)) #t)
    ) ;define

    (define (canonical-action word)
      (let ((p (assoc word %action-table)))
        (and p (cdr p))
      ) ;let
    ) ;define

    (define (char-numeric? c)
      (and (char? c) (<= 48 (char->integer c)) (<= (char->integer c) 57))
    ) ;define

    (define (char-alpha? c)
      (and (char? c)
        (or (and (char>=? c #\a) (char<=? c #\z)) (and (char>=? c #\A) (char<=? c #\Z)))
      ) ;and
    ) ;define

    (define (digits->number chars)
      (let loop
        ((xs chars) (n 0))
        (if (null? xs) n (loop (cdr xs) (+ (* n 10) (- (char->integer (car xs)) 48))))
      ) ;let
    ) ;define

    (define (read-digits text start)
      (let loop
        ((i start) (acc '()))
        (if (and (< i (string-length text)) (char-numeric? (string-ref text i)))
          (loop (+ i 1) (cons (string-ref text i) acc))
          (values (reverse acc) i)
        ) ;if
      ) ;let
    ) ;define

    (define (read-word text start)
      (let loop
        ((i start) (acc '()))
        (if (and (< i (string-length text)) (char-alpha? (string-ref text i)))
          (loop (+ i 1) (cons (string-ref text i) acc))
          (values (reverse acc) i)
        ) ;if
      ) ;let
    ) ;define

    (define (colon-at? text i)
      (and (< i (string-length text)) (char=? (string-ref text i) #\:))
    ) ;define

    (define (bracket-end-at? text i)
      (and (< i (string-length text)) (char=? (string-ref text i) #\]))
    ) ;define

    (define (read-marker-body text after-prefix)
      (let-values (((digits d-end) (read-digits text after-prefix)))
        (if (or (null? digits) (not (colon-at? text d-end)))
          (values #f #f #f)
          (let-values (((letters l-end) (read-word text (+ d-end 1))))
            (if (or (null? letters) (not (bracket-end-at? text l-end)))
              (values #f #f #f)
              (values (digits->number digits)
                (canonical-action (list->string letters))
                (+ l-end 1)
              ) ;values
            ) ;if
          ) ;let-values
        ) ;if
      ) ;let-values
    ) ;define

    (define (read-marker text start)
      (let ((prefix (string-position "[FIX:" text start)))
        (if (not prefix)
          (values #f #f #f)
          (let-values (((id action next) (read-marker-body text (+ prefix 5))))
            (if (and id action (positive? id))
              (values id action next)
              (read-marker text (+ prefix 1))
            ) ;if
          ) ;let-values
        ) ;if
      ) ;let
    ) ;define

    (define (review-fix-parse-progress text)
      (unless (string? text)
        (fail 'type-error "review-fix-parse-progress: text must be a string" text)
      ) ;unless
      (let loop
        ((pos 0) (acc '()))
        (let-values (((id action next) (read-marker text pos)))
          (if (not id)
            (reverse acc)
            (loop next (cons (%make-review-fix-progress id action) acc))
          ) ;if
        ) ;let-values
      ) ;let
    ) ;define

    (define (next-status action status)
      (cond
       ((eq? action 'start) (if (memq status '(pending in-progress)) 'in-progress #f))
       ((eq? action 'fixed) 'done)
       ((eq? action 'skipped) 'skipped)
       ((eq? action 'failed) 'failed)
       (else #f)
      ) ;cond
    ) ;define

    (define (terminal-status? status)
      (memq status '(done skipped failed))
    ) ;define

    (define (apply-entry item target-id new-status)
      (let ((id (review-fix-entry-id item)))
        (let ((status (todo-item-status (review-fix-entry-todo item))))
          (cond ((= id target-id)
                 (if (eq? status new-status) item (copy-entry-with-status item new-status))
                ) ;
                ((and (eq? new-status 'in-progress) (eq? status 'in-progress))
                 (copy-entry-with-status item 'pending)
                ) ;
                (else item)
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (review-fix-state-apply state progress)
      (unless (review-fix-state? state)
        (fail 'type-error
          "review-fix-state-apply: state must be a review-fix-state"
          state
        ) ;fail
      ) ;unless
      (unless (review-fix-progress? progress)
        (fail 'type-error
          "review-fix-state-apply: progress must be a review-fix-progress"
          progress
        ) ;fail
      ) ;unless
      (apply-progress state progress)
    ) ;define

    (define (apply-progress state progress)
      (let ((id (review-fix-progress-id progress))
            (action (review-fix-progress-action progress))
           ) ;
        (if (or (not (exact-integer? id)) (not (positive? id)) (not (action? action)))
          state
          (let ((entry (review-fix-state-ref state id)))
            (if (not entry) state (apply-entry-status state entry id action))
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (apply-entry-status state entry id action)
      (let ((new-status (next-status action (todo-item-status (review-fix-entry-todo entry)))
            ) ;new-status
           ) ;
        (if (not new-status)
          state
          (%make-review-fix-state (map (lambda (item) (apply-entry item id new-status))
                                    (review-fix-state-items state)
                                  ) ;map
          ) ;%make-review-fix-state
        ) ;if
      ) ;let
    ) ;define

    (define (fold-left proc init xs)
      (if (null? xs) init (fold-left proc (proc (car xs) init) (cdr xs)))
    ) ;define

    (define (review-fix-state-apply-text state text)
      (unless (review-fix-state? state)
        (fail 'type-error
          "review-fix-state-apply-text: state must be a review-fix-state"
          state
        ) ;fail
      ) ;unless
      (unless (string? text)
        (fail 'type-error "review-fix-state-apply-text: text must be a string" text)
      ) ;unless
      (fold-left (lambda (progress st) (or (review-fix-state-apply st progress) st))
        state
        (review-fix-parse-progress text)
      ) ;fold-left
    ) ;define

    (define (settle-unconfirmed state)
      (unless (review-fix-state? state)
        (fail 'type-error
          "review-fix-state-finish: state must be a review-fix-state"
          state
        ) ;fail
      ) ;unless
      (%make-review-fix-state
        (map
          (lambda (entry)
            (let ((status (todo-item-status (review-fix-entry-todo entry))))
              (if (terminal-status? status) entry (copy-entry-with-status entry 'unconfirmed))
            ) ;let
          ) ;lambda
          (review-fix-state-items state)
        ) ;map
      ) ;%make-review-fix-state
    ) ;define

    (define (review-fix-state-finish state)
      (settle-unconfirmed state)
    ) ;define

    (define (review-fix-state-abort state)
      (settle-unconfirmed state)
    ) ;define

  ) ;begin
) ;define-library
