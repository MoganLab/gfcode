;;
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode question questionnaire)
  (import (scheme base)
    (liii json)
    (liii list)
    (liii string)
    (liii pi ai config runtime)
    (liii pi ai tools definition)
    (liii pi code core tools read)
  ) ;import
  (export questionnaire-definition)
  (begin
    (define (object-schema props required)
      `(("type" . "object") ("properties" . ,props) ("required" . ,required))
    ) ;define
    (define (array-schema item)
      `(("type" . "array") ("items" . ,item))
    ) ;define
    (define str '(("type" . "string")))
    (define opt-schema
      (object-schema `(("value" . ,str) ("label" . ,str) ("description" . ,str))
        #("value" "label")
      ) ;object-schema
    ) ;define
    (define q-schema
      (object-schema
        `(("id" . ,str)
          ("prompt" . ,str)
          ("label"
           ("type" . "string")
           ("description"
            . "Short tab title shown above the question. For multi-question forms, provide a meaningful title for each tab in the user's language (e.g. 范围, 优先级). Defaults to Q1, Q2 if omitted."))
          ("options" . ,(array-schema opt-schema))
          ("allowOther" ("type" . "boolean")))
        #("id" "prompt" "options")
      ) ;object-schema
    ) ;define
    (define (text obj key)
      (let ((v (json-ref obj key)))
        (unless
          (and (string? v) (not (string-null? (string-trim-both v))))
          (error "Missing question field" key)
        ) ;unless
        v
      ) ;let
    ) ;define
    (define (normalize q i)
      (let* ((id (text q "id"))
             (prompt (text q "prompt"))
             (label (json-ref q "label"))
             (other (json-ref-boolean q "allowOther" #t))
             (opts (json-ref q "options"))
            ) ;
        (unless
          (and (vector? opts) (or other (positive? (vector-length opts))))
          (error "Question has no possible answer")
        ) ;unless
        (vector-for-each (lambda (o) (text o "value") (text o "label")) opts)
        `(("id" . ,id)
          ("prompt" . ,prompt)
          ("label"
           . ,(if (and (string? label) (not (string-null? label)))
                label
                (string-append "Q" (number->string (+ i 1)))))
          ("options" . ,opts)
          ("allowOther" . ,(if other 'true 'false)))
      ) ;let*
    ) ;define
    (define (questions args)
      (let* ((raw (json-ref args "questions"))
             (n (vector-length raw))
             (out (make-vector n))
            ) ;
        (when (zero? n)
          (error "No questions provided")
        ) ;when
        (let loop
          ((i 0) (seen '()))
          (if (= i n)
            out
            (let* ((q (normalize (vector-ref raw i) i)) (id (json-ref q "id")))
              (when (member id seen)
                (error "Duplicate question id")
              ) ;when
              (vector-set! out i q)
              (loop (+ i 1) (cons id seen))
            ) ;let*
          ) ;if
        ) ;let
      ) ;let*
    ) ;define
    (define (answer q choice)
      (let ((id (json-ref q "id")))
        (cond
         ((integer? choice)
          (let ((opt (vector-ref (json-ref q "options") choice)))
            `(("id" . ,id)
              ("value" . ,(text opt "value"))
              ("label" . ,(text opt "label"))
              ("wasCustom" . false)
              ("index" . ,(+ choice 1)))
          ) ;let
         ) ;
         ((and (string? choice) (json-ref-boolean q "allowOther" #f))
          (let ((s (string-trim-both choice)))
            (when (string-null? s)
              (error "Empty answer")
            ) ;when
            `(("id" . ,id) ("value" . ,s) ("label" . ,s) ("wasCustom" . true))
          ) ;let
         ) ;
         (else (error "Invalid answer"))
        ) ;cond
      ) ;let
    ) ;define
    (define (result qs answers cancelled msg err?)
      `((content . #(((type . "text") (text . ,msg))))
        (isError . ,err?)
        (details ("questions" . ,qs)
          ("answers" . ,answers)
          ("cancelled" . ,cancelled)))
    ) ;define
    (define (answer-text a)
      (string-append (text a "id") ": " (text a "value"))
    ) ;define
    (define (execute args . opts)
      (let ((qs #())
            (port (pi-cfg-ref (pi-keyword-value :config opts #f) 'questionnaire-port))
           ) ;
        (catch #t
          (lambda ()
            (set! qs (questions args))
            (if (not port)
              (result qs #() 'true "UI not available" #t)
              (let ((choices (port qs)))
                (if (not choices)
                  (result qs #() 'true "User cancelled the questionnaire" #f)
                  (begin
                    (unless (= (vector-length choices) (vector-length qs))
                      (error "Incomplete answers")
                    ) ;unless
                    (let ((answers (vector-map answer qs choices)))
                      (result qs
                        answers
                        'false
                        (string-join (map answer-text (vector->list answers)) "\n")
                        #f
                      ) ;result
                    ) ;let
                  ) ;begin
                ) ;if
              ) ;let
            ) ;if
          ) ;lambda
          (lambda _ (result qs #() 'true "Invalid questionnaire or failed UI request" #t))
        ) ;catch
      ) ;let
    ) ;define
    (define (questionnaire-definition)
      (pi-tool-definition "question"
        "Ask the user one or more questions, with choices and optional custom answers."
        (object-schema `(("questions" . ,(array-schema q-schema))) #("questions"))
        execute
        "Ask the user one or more questions"
        '()
        ;; 交互式工具：所在批次整批串行，避免与其他工具并发抓占 UI
        'sequential
      ) ;pi-tool-definition
    ) ;define
  ) ;begin
) ;define-library
