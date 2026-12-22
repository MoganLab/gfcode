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
    (liii pi code core tools read)
    (liii pi code core extensions render)
    (liii pi code core extensions tool-def)
    (gfcode question model)
    (gfcode question renderer)
  ) ;import
  (export questionnaire-definition question-render-call question-render-result)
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

    (define (result qs answers cancelled msg err?)
      `((content . #(((type . "text") (text . ,msg))))
        (isError . ,err?)
        (details ("questions" . ,qs)
          ("answers" . ,answers)
          ("cancelled" . ,cancelled)))
    ) ;define

    (define (%resolve-choices qs custom-ui)
      (if (procedure? custom-ui)
        (let ((value (custom-ui "questionnaire" (list (vector->list (questions->json qs))))))
          (when
            (and value (not (= (vector-length value) (vector-length qs))))
            (error "Incomplete answers")
          ) ;when
          value
        ) ;let
        'no-ui
      ) ;if
    ) ;define

    (define (execute args . opts)
      (let ((qs-json #()) (cfg (pi-keyword-value :config opts #f)))
        (catch #t
          (lambda ()
            (let* ((qs (questions-from-args args)) (json-qs (questions->json qs)))
              (set! qs-json json-qs)
              (let ((choices (%resolve-choices qs (pi-cfg-ref cfg 'custom-ui #f))))
                (cond ((eq? choices 'no-ui) (result qs-json #() 'true "UI not available" #t))
                      ((not choices) (result qs-json #() 'true "User cancelled the questionnaire" #f))
                      (else
                        (let ((answers (vector-map question-answer-from-choice qs choices)))
                          (result qs-json
                            (vector-map question-answer->json answers)
                            'false
                            (string-join (map question-answer-text (vector->list answers)) "\n")
                            #f
                          ) ;result
                        ) ;let
                      ) ;else
                ) ;cond
              ) ;let
            ) ;let*
          ) ;lambda
          (lambda _
            (result qs-json #() 'true "Invalid questionnaire or failed UI request" #t)
          ) ;lambda
        ) ;catch
      ) ;let
    ) ;define
    (define (question-render-call args theme ctx)
      (format-question-call-segments args)
    ) ;define

    (define (question-render-result result options theme ctx)
      (format-question-result-lines result)
    ) ;define

    (define (questionnaire-definition)
      (make-extension-tool-def "question"
        "Ask the user one or more questions, with choices and optional custom answers."
        (object-schema `(("questions" . ,(array-schema q-schema))) #("questions"))
        execute
        :snippet        "Ask the user one or more questions"
        :guidelines     '()
        :execution-mode 'sequential
        :render-call    question-render-call
        :render-result  question-render-result
      ) ;make-extension-tool-def
    ) ;define
  ) ;begin
) ;define-library
