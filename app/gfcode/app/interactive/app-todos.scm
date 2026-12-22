;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive app-todos)
  (export pi-app-todos-snapshot pi-app-sync-todos-snapshot!
    pi-app-clear-todos-snapshot! pi-app-todos-active? pi-app-open-todos!
    pi-app-try-todos! %todos-snapshot-widget-title
  ) ;export
  (import (scheme base)
    (liii list)
    (liii string)
    (liii tui)
    (liii tui component)
    (liii pi code core extensions)
    (gfcode view preview)
    (gfcode view todo)
    (gfcode view todo-item)
    (gfcode app interactive state)
    (gfcode app interactive render)
  ) ;import
  (begin
    (define %todos-snapshot-widget-title "todos-snapshot")

    (define (%entry->todo-item entry)
      (and (pair? entry)
        (catch #t
          (lambda ()
            (let ((id (pi-completion-assoc-ref entry 'id))
                  (title (pi-completion-assoc-ref entry 'title))
                 ) ;
              (and (exact-integer? id)
                (positive? id)
                (string? title)
                (make-todo-item id
                  title
                  (pi-completion-assoc-ref entry 'status)
                  (pi-completion-assoc-ref entry 'severity)
                  (pi-completion-assoc-ref entry 'location)
                  (pi-completion-assoc-ref entry 'description)
                ) ;make-todo-item
              ) ;and
            ) ;let
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define

    (define (pi-app-todos-snapshot app)
      (let ((snapshot (%pi-app-todos-snapshot app)))
        (if (and (list? snapshot) (pair? snapshot))
          (fold-right (lambda (entry acc)
                        (let ((item (%entry->todo-item entry)))
                          (if item (cons item acc) acc)))
            '()
            snapshot)
          '()
        ) ;if
      ) ;let
    ) ;define

    (define (pi-app-todos-active? app)
      (let ((sel (pi-app-active-selector app)))
        (and (component? sel)
          (let ((data (component-data sel)))
            (and (pair? data) (eq? (car data) 'todos))
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    (define (pi-app-open-todos! app)
      (let ((items (pi-app-todos-snapshot app)))
        (if (null? items)
          #f
          (let ((box (vector #f)))
            (let* ((comp (make-read-only-preview (pi-app-term app)
                            "Todos"
                            (lambda (w) (todo-full-lines items w))
                            (lambda (result)
                              (when (eq? (pi-app-active-selector app)
                                      (vector-ref box 0)
                                    ) ;eq?
                                (%pi-app-active-selector-set! app #f)
                              ) ;when
                              (pi-app-render! app)
                              #t
                            ) ;lambda
                            'full
                            #f
                            #t
                            #t
                          ) ;make-read-only-preview
                   ) ;comp
                   (data (component-data comp))
                   (mode-slot (find
                                (lambda (x) (and (pair? x) (eq? (car x) 'preview-mode)))
                                data
                              ) ;find
                   ) ;mode-slot
                  ) ;
              (vector-set! box 0 comp)
              (component-data-set! comp
                (if mode-slot
                  (list 'todos 'read-only-preview mode-slot)
                  '(todos read-only-preview)
                ) ;if
              ) ;component-data-set!
              (%pi-app-active-selector-set! app comp)
              (editor-set-text! (pi-app-editor app) "")
              (pi-app-render! app)
              #t
            ) ;let*
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (pi-app-clear-todos-snapshot! app)
      (%pi-app-todos-snapshot-set! app #f)
      (when (pi-app-todos-active? app)
        (%pi-app-active-selector-set! app #f)
        (pi-app-render! app)
      ) ;when
      #t
    ) ;define

    (define (pi-app-sync-todos-snapshot! app value)
      (if (and (list? value) (pair? value))
        (begin
          (%pi-app-todos-snapshot-set! app value)
          #t
        ) ;begin
        (pi-app-clear-todos-snapshot! app)
      ) ;if
    ) ;define

    (define (pi-app-try-todos! app command args)
      (let ((name (if (string? command)
                    command
                    (extension-command-def-name command))))
        (and (or (equal? name "todos") (equal? name "/todos"))
          (string? args)
          (string-null? args)
          (pair? (pi-app-todos-snapshot app))
          (pi-app-open-todos! app)
        ) ;and
      ) ;let
    ) ;define
  ) ;begin
) ;define-library