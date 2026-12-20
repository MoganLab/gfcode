(define-library (gfcode plan-mode state)
  (export initial-state planning? executing? todos saved-tools saved-model
    toggle-plan accept-plan start-execution pause-execution mark-progress
    finished? snapshot restore-state assistant-text todo-lines plan-markdown
    plan-replan-arg
  ) ;export
  (import (scheme base)
    (liii string)
    (liii list)
    (liii json)
    (liii pi ai message)
    (gfcode app interactive plan-constants)
    (gfcode plan-mode rules)
  ) ;import
  (begin
    (define (filter-map proc xs)
      (filter (lambda (x) x) (map proc xs))
    ) ;define
    (define-record-type <plan-state>
      (make-state mode tools model todos markdown)
      plan-state?
      (mode state-mode)
      (tools saved-tools)
      (model saved-model)
      (todos todos)
      (markdown plan-markdown)
    ) ;define-record-type
    (define initial-state (make-state 'normal '() #f '() ""))
    (define (planning? s)
      (eq? (state-mode s) 'planning)
    ) ;define
    (define (executing? s)
      (eq? (state-mode s) 'executing)
    ) ;define
    (define* (toggle-plan s tools (model #f))
      (if (planning? s) initial-state (make-state 'planning tools model '() ""))
    ) ;define*
    (define* (accept-plan s lines (markdown #f))
      (make-state 'planning
        (saved-tools s)
        (saved-model s)
        (map (lambda (v) (cons v #f)) lines)
        (if (string? markdown) markdown "")
      ) ;make-state
    ) ;define*
    (define (start-execution s)
      (make-state 'executing
        (saved-tools s)
        (saved-model s)
        (todos s)
        (plan-markdown s)
      ) ;make-state
    ) ;define
    (define (pause-execution s)
      (if (executing? s)
        (make-state 'planning
          (saved-tools s)
          (saved-model s)
          (todos s)
          (plan-markdown s)
        ) ;make-state
        s
      ) ;if
    ) ;define
    (define (mark-progress s text final?)
      (let ((all? (and final? (plan-complete? text))))
        (make-state (state-mode s)
          (saved-tools s)
          (saved-model s)
          (map
            (lambda (item n) (cons (car item) (or (cdr item) all? (step-done? text n))))
            (todos s)
            (iota (length (todos s)) 1)
          ) ;map
          (plan-markdown s)
        ) ;make-state
      ) ;let
    ) ;define
    (define (finished? s)
      (and (executing? s) (pair? (todos s)) (every cdr (todos s)))
    ) ;define
    (define (todo-lines s)
      (map
        (lambda (item n)
          (string-append (number->string n) (if (cdr item) ". ✓ " ". ☐ ") (car item))
        ) ;lambda
        (todos s)
        (iota (length (todos s)) 1)
      ) ;map
    ) ;define
    (define (bool b)
      (if b 'true 'false)
    ) ;define
    (define (snapshot s)
      (let ((model (saved-model s))
            (base
              (list (cons "enabled" (bool (planning? s)))
                (cons "executing" (bool (executing? s)))
                (cons "toolsBeforePlanMode" (list->vector (saved-tools s)))
                (cons "todos"
                  (list->vector
                    (map
                      (lambda (i n)
                        (list (cons "step" n) (cons "text" (car i)) (cons "completed" (bool (cdr i))))
                      ) ;lambda
                      (todos s)
                      (iota (length (todos s)) 1)
                    ) ;map
                  ) ;list->vector
                ) ;cons
              ) ;list
            ) ;base
           ) ;
        (append base
          (if model
            (list
              (cons "modelBeforePlanMode"
                (list (cons "provider" (car model)) (cons "modelId" (cdr model)))
              ) ;cons
            ) ;list
            '()
          ) ;if
          (if (string-null? (plan-markdown s))
            '()
            (list (cons "planMarkdown" (plan-markdown s)))
          ) ;if
        ) ;append
      ) ;let
    ) ;define
    (define* (assistant-text msg (visible-only? #f))
      (let* ((obj (if (pi-assistant-message? msg) (pi-message->json msg) msg))
             (blocks (and (json-object? obj)
                       (equal? "assistant" (json-ref obj "role"))
                       (json-ref obj "content")
                     ) ;and
             ) ;blocks
            ) ;
        (if (vector? blocks)
          (string-join
            (filter-map
              (lambda (b)
                (let ((k (and (json-object? b) (json-ref b "type"))))
                  (and (or (equal? k "text") (and (not visible-only?) (equal? k "thinking")))
                    (string? (json-ref b k))
                    (json-ref b k)
                  ) ;and
                ) ;let
              ) ;lambda
              (vector->list blocks)
            ) ;filter-map
            "\n"
          ) ;string-join
          ""
        ) ;if
      ) ;let*
    ) ;define*
    (define (decode-model obj)
      (and (json-object? obj)
        (let ((provider (json-ref-string obj "provider" ""))
              (id (json-ref-string obj "modelId" ""))
             ) ;
          (and (not (string-null? (string-trim-both provider)))
            (not (string-null? (string-trim-both id)))
            (cons provider id)
          ) ;and
        ) ;let
      ) ;and
    ) ;define
    (define (decode data tools flag)
      (let* ((raw (json-ref data "toolsBeforePlanMode"))
             (items (json-ref data "todos"))
             (mode
               (cond ((json-ref-boolean data "executing" #f) 'executing)
                     ((or (json-ref-boolean data "enabled" #f)
                        (and flag (null? (json-ref data "enabled")))
                      ) ;or
                      'planning
                     ) ;
                     (else 'normal)
               ) ;cond
             ) ;mode
             (saved
               (if (vector? raw)
                 (filter (lambda (n) (member n tools)) (vector->list raw))
                 tools
               ) ;if
             ) ;saved
             (steps
               (if (vector? items)
                 (filter-map
                   (lambda (i)
                     (and (json-object? i)
                       (string? (json-ref i "text"))
                       (cons (json-ref i "text") (json-ref-boolean i "completed" #f))
                     ) ;and
                   ) ;lambda
                   (vector->list items)
                 ) ;filter-map
                 '()
               ) ;if
             ) ;steps
             (model (decode-model (json-ref data "modelBeforePlanMode")))
             (markdown (json-ref-string data "planMarkdown" ""))
            ) ;
        (if (eq? mode 'normal)
          initial-state
          (make-state mode saved model steps markdown)
        ) ;if
      ) ;let*
    ) ;define
    (define* (restore-state entries tools flag (model #f))
      (let loop
        ((ls entries)
         (s (if flag (toggle-plan initial-state tools model) initial-state))
         (boundary? #f)
        ) ;
        (if (null? ls)
          s
          (let* ((e (car ls)) (kind (json-ref e "type")) (type (json-ref e "customType")))
            (cond
             ((and (equal? kind "custom")
                (equal? type "plan-mode")
                (json-object? (json-ref e "data"))
              ) ;and
              (let ((next (decode (json-ref e "data") tools flag)))
                (loop (cdr ls) next (and boundary? (executing? next) (executing? s)))
              ) ;let
             ) ;
             ((and (equal? kind "custom_message") (equal? type "plan-mode-execute"))
              (loop (cdr ls) s #t)
             ) ;
             ((and boundary? (executing? s) (equal? kind "message"))
              (loop (cdr ls)
                (mark-progress s (assistant-text (json-ref e "message") #t) #f)
                #t
              ) ;loop
             ) ;
             (else (loop (cdr ls) s boundary?))
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
