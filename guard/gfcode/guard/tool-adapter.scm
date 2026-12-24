;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard tool-adapter)
  (import (scheme base)
    (liii gfsh parser)
    (liii string)
    (liii gfsh state)
    (gfcode guard ast)
    (gfcode guard config)
    (gfcode guard policy)
    (gfcode guard workspace)
    (gfcode guard types)
  ) ;import
  (export sh-guard-check-bash sh-guard-check-tool-call
    sh-guard-check-tool-call-with-policy sh-guard-decision-reason
  ) ;export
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

    (define (payload-field payload key)
      (let ((entry (or (assq key payload) (assoc key payload))))
        (and entry (cdr entry))
      ) ;let
    ) ;define

    (define (input-path input)
      (and (list? input)
        (let ((entry (or (assoc "path" input) (assq 'path input))))
          (and entry (cdr entry))
        ) ;let
      ) ;and
    ) ;define

    (define (file-tool-invocation tool raw-path)
      (list (cons 'tool tool)
        (cons 'command tool)
        (cons 'args (list raw-path))
        (cons 'dynamic-command? #f)
        (cons 'dynamic-args? #f)
        (cons 'write-target raw-path)
      ) ;list
    ) ;define

    (define (sh-guard-msys-message tool raw-path)
      (let* ((full (sh-msys-error-message tool raw-path))
             (prefix "gfsh: ")
             (n (string-length prefix))
            ) ;
        (if (and (>= (string-length full) n) (string=? (substring full 0 n) prefix))
          (substring full n (string-length full))
          full
        ) ;if
      ) ;let*
    ) ;define

    (define (sh-guard-block-msys-path tool raw-path)
      (make-sh-guard-block (sh-guard-msys-message tool raw-path) "block.msys-path")
    ) ;define

    (define (sh-guard-msys-block tool input)
      (let ((raw-path (input-path input)))
        (and (string? raw-path)
          (sh-msys-drive-path? raw-path)
          (not (sh-map-windows-path-reducible? raw-path))
          (sh-guard-block-msys-path tool raw-path)
        ) ;and
      ) ;let
    ) ;define

    (define (sh-guard-check-file-tool tool input cwd policy)
      (cond ((sh-guard-policy-config-error policy)
             (make-sh-guard-block (sh-guard-policy-config-error policy) "config.error")
            ) ;
            ((not (string? (input-path input)))
             (make-sh-guard-block (string-append "Guard requires " tool " input.path to be a string")
               "input.error"
             ) ;make-sh-guard-block
            ) ;
            (else
              (sh-guard-decide-invocations (list (file-tool-invocation tool (input-path input)))
                policy
                cwd
              ) ;sh-guard-decide-invocations
            ) ;else
      ) ;cond
    ) ;define

    (define (check-payload payload cwd policy)
      (let ((tool (payload-field payload 'tool)) (input (payload-field payload 'input)))
        (cond
         ((equal? tool "bash")
          (decision->event (sh-guard-check-bash (input-command input) cwd policy))
         ) ;
         ((member tool '("read" "edit" "write"))
          (let ((msys (sh-guard-msys-block tool input)))
            (if msys
              (decision->event msys)
              (if (member tool '("edit" "write"))
                (decision->event (sh-guard-check-file-tool tool input cwd policy))
                'continue
              ) ;if
            ) ;if
          ) ;let
         ) ;
         (else 'continue)
        ) ;cond
      ) ;let
    ) ;define

    (define* (sh-guard-check-tool-call-with-policy cwd policy (extra-workspaces '()))
      (lambda (payload)
        (catch #t
          (lambda ()
            (sh-guard-with-extra-workspaces extra-workspaces
              (lambda () (check-payload payload cwd policy))
            ) ;sh-guard-with-extra-workspaces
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
    ) ;define*

    (define (sh-guard-check-tool-call cwd . opt-paths)
      (sh-guard-check-tool-call-with-policy cwd
        (apply sh-guard-load-policy cwd opt-paths)
      ) ;sh-guard-check-tool-call-with-policy
    ) ;define

  ) ;begin
) ;define-library
