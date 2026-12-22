;;
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode question model)
  (import (scheme base) (liii json) (liii string))
  (export make-question-option question-option? question-option-value
    question-option-label question-option-description make-question question?
    question-id question-prompt question-label question-options
    question-allow-other? make-question-answer question-answer?
    question-answer-id question-answer-value question-answer-label
    question-answer-was-custom? question-answer-index question-option-from-json
    question-from-json questions-from-args question->json questions->json
    question-answer-from-choice question-answer->json question-answer-text
  ) ;export
  (begin
    (define-record-type <question-option>
      (make-question-option value label description)
      question-option?
      (value question-option-value)
      (label question-option-label)
      (description question-option-description)
    ) ;define-record-type

    (define-record-type <question>
      (make-question id prompt label options allow-other?)
      question?
      (id question-id)
      (prompt question-prompt)
      (label question-label)
      (options question-options)
      (allow-other? question-allow-other?)
    ) ;define-record-type

    (define-record-type <question-answer>
      (make-question-answer id value label was-custom? index)
      question-answer?
      (id question-answer-id)
      (value question-answer-value)
      (label question-answer-label)
      (was-custom? question-answer-was-custom?)
      (index question-answer-index)
    ) ;define-record-type

    (define (%required-text obj key)
      (let ((v (json-ref obj key)))
        (unless
          (and (string? v) (not (string-null? (string-trim-both v))))
          (error "Missing question field" key)
        ) ;unless
        v
      ) ;let
    ) ;define

    (define (%option->json option)
      (let ((value (question-option-value option))
            (label (question-option-label option))
            (description (question-option-description option))
           ) ;
        (if (and (string? description) (not (string-null? description)))
          `(("value" . ,value)
            ("label" . ,label)
            ("description" . ,description))
          `(("value" . ,value) ("label" . ,label))
        ) ;if
      ) ;let
    ) ;define

    (define (question-option-from-json obj)
      (let* ((value (%required-text obj "value"))
             (label (%required-text obj "label"))
             (description (json-ref obj "description"))
            ) ;
        (make-question-option value label (if (string? description) description #f))
      ) ;let*
    ) ;define

    (define (question-from-json q i)
      (let* ((id (%required-text q "id"))
             (prompt (%required-text q "prompt"))
             (label (json-ref q "label"))
             (other (json-ref-boolean q "allowOther" #t))
             (opts (json-ref q "options"))
            ) ;
        (unless
          (and (vector? opts) (or other (positive? (vector-length opts))))
          (error "Question has no possible answer")
        ) ;unless
        (let ((n (vector-length opts)) (options (make-vector (vector-length opts))))
          (let loop
            ((j 0))
            (when (< j n)
              (vector-set! options j (question-option-from-json (vector-ref opts j)))
              (loop (+ j 1))
            ) ;when
          ) ;let
          (make-question id
            prompt
            (if (and (string? label) (not (string-null? label)))
              label
              (string-append "Q" (number->string (+ i 1)))
            ) ;if
            options
            other
          ) ;make-question
        ) ;let
      ) ;let*
    ) ;define

    (define (questions-from-args args)
      (let ((raw (json-ref args "questions")))
        (unless (vector? raw)
          (error "Questions must be a vector")
        ) ;unless
        (let ((n (vector-length raw)) (out (make-vector (vector-length raw))))
          (when (zero? n)
            (error "No questions provided")
          ) ;when
          (let loop
            ((i 0) (seen '()))
            (when (< i n)
              (let* ((q (question-from-json (vector-ref raw i) i)) (id (question-id q)))
                (when (member id seen)
                  (error "Duplicate question id")
                ) ;when
                (vector-set! out i q)
                (loop (+ i 1) (cons id seen))
              ) ;let*
            ) ;when
          ) ;let
          out
        ) ;let
      ) ;let
    ) ;define

    (define (question->json q)
      `(("id" . ,(question-id q))
        ("prompt" . ,(question-prompt q))
        ("label" . ,(question-label q))
        ("options" . ,(vector-map %option->json (question-options q)))
        ("allowOther" . ,(if (question-allow-other? q) 'true 'false)))
    ) ;define

    (define (questions->json questions)
      (vector-map question->json questions)
    ) ;define

    (define (question-answer-from-choice q choice)
      (let ((id (question-id q)))
        (cond
         ((integer? choice)
          (let ((opt (vector-ref (question-options q) choice)))
            (make-question-answer id
              (question-option-value opt)
              (question-option-label opt)
              #f
              (+ choice 1)
            ) ;make-question-answer
          ) ;let
         ) ;
         ((and (string? choice) (question-allow-other? q))
          (let ((s (string-trim-both choice)))
            (when (string-null? s)
              (error "Empty answer")
            ) ;when
            (make-question-answer id s s #t #f)
          ) ;let
         ) ;
         (else (error "Invalid answer"))
        ) ;cond
      ) ;let
    ) ;define

    (define (question-answer->json a)
      (let ((base `(("id" . ,(question-answer-id a))
                    ("value" . ,(question-answer-value a))
                    ("label" . ,(question-answer-label a))
                    ("wasCustom"
                     . ,(if (question-answer-was-custom? a) 'true 'false)))
            ) ;base
           ) ;
        (if (question-answer-was-custom? a)
          base
          (append base (list (cons "index" (question-answer-index a))))
        ) ;if
      ) ;let
    ) ;define

    (define (question-answer-text a)
      (string-append (question-answer-id a) ": " (question-answer-value a))
    ) ;define
  ) ;begin
) ;define-library
