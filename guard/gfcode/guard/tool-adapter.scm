;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard tool-adapter)
  (import (scheme base)
    (liii gfsh parser)
    (liii string)
    (gfcode guard ast)
    (gfcode guard config)
    (gfcode guard types)
  ) ;import
  (export sh-guard-check-bash sh-guard-check-tool-call sh-guard-decision-reason)
  (begin

    (define (error-message key args)
      (if (and (pair? args) (string? (car args)))
        (car args)
        (object->string (cons key args))
      ) ;if
    ) ;define

    (define (sh-guard-decision-reason decision)
      (let loop
        ((rest (sh-guard-decision-violations decision)))
        (cond ((null? rest) "Tool execution blocked by Guard")
              ((and (eq? (sh-guard-decision-effect decision) 'block)
                 (eq? (sh-guard-violation-effect (car rest)) 'block)
               ) ;and
               (sh-guard-violation-reason (car rest))
              ) ;
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (decision->event decision)
      (if (eq? (sh-guard-decision-effect decision) 'block)
        (list 'block (sh-guard-decision-reason decision))
        'continue
      ) ;if
    ) ;define

    (define (analysis-block command key args)
      (make-sh-guard-block (string-append "Guard analysis failed closed: " (error-message key args))
        "analysis.error"
      ) ;make-sh-guard-block
    ) ;define

    (define (sh-guard-check-bash command cwd policy)
      (cond ((not (string? command))
             (make-sh-guard-block "Guard requires bash input.command to be a string"
               "input.error"
             ) ;make-sh-guard-block
            ) ;
            ((sh-guard-policy-config-error policy)
             (make-sh-guard-block (sh-guard-policy-config-error policy) "config.error")
            ) ;
            (else
              (catch #t
                (lambda () (sh-guard-check-ast (bash->sh-stem command) cwd policy))
                (lambda (key . args) (analysis-block command key args))
              ) ;catch
            ) ;else
      ) ;cond
    ) ;define

    (define (input-command input)
      (and (list? input)
        (let ((entry (or (assq 'command input) (assoc "command" input))))
          (and entry (cdr entry))
        ) ;let
      ) ;and
    ) ;define

    (define (sh-guard-check-tool-call cwd . opt-paths)
      (let ((policy (apply sh-guard-load-policy cwd opt-paths)))
        (lambda (payload)
          (catch #t
            (lambda ()
              (let ((tool-entry (assq 'tool payload)))
                (if (and tool-entry (equal? (cdr tool-entry) "bash"))
                  (let* ((input-entry (assq 'input payload))
                         (input (and input-entry (cdr input-entry)))
                        ) ;
                    (decision->event (sh-guard-check-bash (input-command input) cwd policy))
                  ) ;let*
                  'continue
                ) ;if
              ) ;let
            ) ;lambda
            (lambda (key . args)
              (list 'block
                (string-append "Guard internal error; execution blocked: "
                  (error-message key args)
                ) ;string-append
              ) ;list
            ) ;lambda
          ) ;catch
        ) ;lambda
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
