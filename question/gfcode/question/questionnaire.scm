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
    ;; 解析问卷 UI：优先通用 custom-ui（命名工厂前台构造组件），
    ;; 兼容旧端口路径。返回 (choices vector) | #f(取消) | 'no-ui。
    (define (%resolve-choices qs custom-ui port)
      (cond
       ((procedure? custom-ui)
        (let* ((req (make-extension-custom-request "questionnaire" (list (vector->list qs))))
               (reply (custom-ui req))
               (value (and (extension-custom-response? reply) (extension-custom-response-value reply))
               ) ;value
              ) ;
          (if value
            (begin
              (unless (= (vector-length value) (vector-length qs))
                (error "Incomplete answers")
              ) ;unless
              value
            ) ;begin
            #f
          ) ;if
        ) ;let*
       ) ;
       ((not port) 'no-ui)
       (else
         (let ((choices (port qs)))
           (when
             (and choices (not (= (vector-length choices) (vector-length qs))))
             (error "Incomplete answers")
           ) ;when
           choices
         ) ;let
       ) ;else
      ) ;cond
    ) ;define

    (define (execute args . opts)
      (let ((qs #()) (cfg (pi-keyword-value :config opts #f)))
        (catch #t
          (lambda ()
            (set! qs (questions args))
            (let* ((custom-ui (pi-cfg-ref cfg 'custom-ui #f))
                   (port (pi-cfg-ref cfg 'questionnaire-port #f))
                   (choices (%resolve-choices qs custom-ui port))
                  ) ;
              (cond ((eq? choices 'no-ui) (result qs #() 'true "UI not available" #t))
                    ((not choices) (result qs #() 'true "User cancelled the questionnaire" #f))
                    (else
                      (let ((answers (vector-map answer qs choices)))
                        (result qs
                          answers
                          'false
                          (string-join (map answer-text (vector->list answers)) "\n")
                          #f
                        ) ;result
                      ) ;let
                    ) ;else
              ) ;cond
            ) ;let*
          ) ;lambda
          (lambda _ (result qs #() 'true "Invalid questionnaire or failed UI request" #t))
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
        :snippet    "Ask the user one or more questions"
        :guidelines '()
        ;; 交互式工具：所在批次整批串行，避免与其他工具并发抓占 UI
        :execution-mode 'sequential
        :render-call    question-render-call
        :render-result  question-render-result
      ) ;make-extension-tool-def
    ) ;define
  ) ;begin
) ;define-library
