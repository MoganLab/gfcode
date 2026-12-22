;; Copyright (C) 2026 The Goldfish Scheme Authors. MIT License.
(define-library (gfcode view todo-item)
  (export make-todo-item todo-item? todo-item-id todo-item-title
    todo-item-status todo-item-severity todo-item-location todo-item-description
    todo-current?
  ) ;export
  (import (scheme base)
    (only (liii string) string-trim-both string-null?)
    (only (liii error) type-error value-error)
  ) ;import
  (begin
    (define %todo-statuses '(pending in-progress done skipped failed unconfirmed))

    (define (todo-status? x)
      (and (memq x %todo-statuses) #t)
    ) ;define

    (define-record-type <todo-item>
      (%make-todo-item id title status severity location description)
      todo-item?
      (id todo-item-id)
      (title todo-item-title)
      (status todo-item-status)
      (severity todo-item-severity)
      (location todo-item-location)
      (description todo-item-description)
    ) ;define-record-type

    (define (optional-string? x)
      (or (not x) (string? x))
    ) ;define

    (define (make-todo-item id title status . rest)
      (let ((severity (and (pair? rest) (car rest)))
            (location (and (pair? rest) (pair? (cdr rest)) (cadr rest)))
            (description (and (pair? rest) (pair? (cdr rest)) (pair? (cddr rest)) (car (cddr rest)))
            ) ;description
           ) ;
        (unless (and (exact-integer? id) (positive? id))
          (type-error "make-todo-item: id must be a positive integer" id)
        ) ;unless
        (unless (string? title)
          (type-error "make-todo-item: title must be a string" title)
        ) ;unless
        (unless (symbol? status)
          (type-error "make-todo-item: status must be a symbol" status)
        ) ;unless
        (unless (optional-string? severity)
          (type-error "make-todo-item: severity must be a string or #f" severity)
        ) ;unless
        (unless (optional-string? location)
          (type-error "make-todo-item: location must be a string or #f" location)
        ) ;unless
        (unless (optional-string? description)
          (type-error "make-todo-item: description must be a string or #f" description)
        ) ;unless
        (if (string-null? (string-trim-both title))
          (value-error "make-todo-item: title must not be blank")
          (if (todo-status? status)
            (%make-todo-item id title status severity location description)
            (value-error "make-todo-item: status must be one of pending, in-progress, done, skipped, failed, unconfirmed"
              status
            ) ;value-error
          ) ;if
        ) ;if
      ) ;let
    ) ;define

    (define (todo-current? item)
      (unless (todo-item? item)
        (type-error "todo-current?: item must be a todo-item" item)
      ) ;unless
      (eq? (todo-item-status item) 'in-progress)
    ) ;define
  ) ;begin
) ;define-library
