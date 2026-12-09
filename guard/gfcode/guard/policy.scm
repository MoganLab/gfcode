;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard policy)
  (import (scheme base)
    (scheme char)
    (liii list)
    (liii string)
    (srfi srfi-13)
    (gfcode guard types)
  ) ;import
  (export sh-guard-canonical-command
    sh-guard-match-invocations
    sh-guard-decide-invocations
  ) ;export
  (begin

    (define (last-index text char)
      (let loop
        ((index (- (string-length text) 1)))
        (cond ((< index 0) -1)
              ((char=? (string-ref text index) char) index)
              (else (loop (- index 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (sh-guard-canonical-command name)
      (let* ((text (if (symbol? name) (symbol->string name) name))
             (separator (max (last-index text #\\) (last-index text #\/)))
             (base (if (>= separator 0) (substring text (+ separator 1)) text))
             (lower (string-downcase base))
             (dot (last-index lower #\.))
            ) ;
        (if
          (and (> dot 0) (member (substring lower (+ dot 1)) '("exe" "cmd" "bat"
                                                               "com")))
          (substring lower 0 dot)
          lower
        ) ;if
      ) ;let*
    ) ;define

    (define (invocation-field invocation key)
      (cdr (assq key invocation))
    ) ;define

    (define (display-command invocation)
      (string-append (invocation-field invocation 'command)
        (let loop
          ((args (invocation-field invocation 'args)) (result ""))
          (if (null? args)
            result
            (loop (cdr args)
              (string-append result " " (if (string? (car args)) (car args) "<dynamic>"))
            ) ;loop
          ) ;if
        ) ;let
      ) ;string-append
    ) ;define

    (define (option-present? actual expected)
      (let ((prefix (string-append expected "=")))
        (or (string=? actual expected) (string-prefix? prefix actual))
      ) ;let
    ) ;define

    (define (has-option? args option)
      (let loop
        ((rest args))
        (cond ((null? rest) #f)
              ((not (string? (car rest))) #f)
              ((string=? (car rest) "--") #f)
              ((option-present? (car rest) option) #t)
              ((and (string-prefix? "-" (car rest))
                 (not (string-prefix? "--" (car rest)))
                 (> (string-length option) 2)
                 (string-prefix? "-" option)
                 (not (string-prefix? "--" option))
               ) ;and
               (string-contains? (substring (car rest) 1) (substring option 1))
              ) ;
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (static-args-equal? actual expected)
      (cond ((null? expected) (null? actual))
            ((null? actual) #f)
            ((not (string? (car actual))) #f)
            ((string=? (car actual) (car expected))
             (static-args-equal? (cdr actual) (cdr expected))
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    (define (matches-args? rule invocation)
      (let ((expected (sh-guard-rule-args rule))
            (actual (invocation-field invocation 'args))
           ) ;
        (if expected (static-args-equal? actual expected) #t)
      ) ;let
    ) ;define

    (define (matches-subcommand? rule invocation)
      (let ((expected (sh-guard-rule-subcommand rule))
            (args (invocation-field invocation 'args))
           ) ;
        (if expected
          (let loop
            ((rest args))
            (cond ((null? rest) #f)
                  ((not (string? (car rest))) #f)
                  ((string=? (car rest) expected) #t)
                  ((string-prefix? "-" (car rest)) (loop (cdr rest)))
                  (else #f)
            ) ;cond
          ) ;let
          #t
        ) ;if
      ) ;let
    ) ;define

    (define (dynamic-condition-matches? rule invocation)
      (and (invocation-field invocation 'dynamic-args?)
        (string=? (sh-guard-rule-dynamic-args rule) "block")
      ) ;and
    ) ;define

    (define (static-conditions-match? rule invocation)
      (and (matches-args? rule invocation)
        (matches-subcommand? rule invocation)
        (every (lambda (option) (has-option? (invocation-field invocation 'args) option))
          (sh-guard-rule-required-options rule)
        ) ;every
        (not
          (any (lambda (option) (has-option? (invocation-field invocation 'args) option))
            (sh-guard-rule-forbidden-options rule)
          ) ;any
        ) ;not
      ) ;and
    ) ;define

    (define (matches? rule invocation)
      (and (string=? (sh-guard-canonical-command (invocation-field invocation 'command))
             (sh-guard-canonical-command (sh-guard-rule-command rule))
           ) ;string=?
        (static-conditions-match? rule invocation)
        (or (not (invocation-field invocation 'dynamic-args?))
          (string=? (sh-guard-rule-dynamic-args rule) "block")
        ) ;or
      ) ;and
    ) ;define

    (define (dynamic-rule-matches? rule invocation)
      (and (string=? (sh-guard-canonical-command (invocation-field invocation 'command))
             (sh-guard-canonical-command (sh-guard-rule-command rule))
           ) ;string=?
        (invocation-field invocation 'dynamic-args?)
        (string=? (sh-guard-rule-dynamic-args rule) "block")
        (matches-subcommand? rule invocation)
        (every (lambda (option) (has-option? (invocation-field invocation 'args) option))
          (sh-guard-rule-required-options rule)
        ) ;every
        (not
          (any (lambda (option) (has-option? (invocation-field invocation 'args) option))
            (sh-guard-rule-forbidden-options rule)
          ) ;any
        ) ;not
      ) ;and
    ) ;define

    (define (rule->violation rule invocation)
      (make-sh-guard-violation (sh-guard-rule-id rule)
        (sh-guard-rule-effect rule)
        (sh-guard-rule-priority rule)
        (sh-guard-rule-reason rule)
        (display-command invocation)
        (invocation-field invocation 'dynamic-args?)
      ) ;make-sh-guard-violation
    ) ;define

    (define (sh-guard-match-invocations invocations policy)
      (append-map
        (lambda (invocation)
          (map (lambda (rule) (rule->violation rule invocation))
            (filter (lambda (rule)
                      (or (matches? rule invocation) (dynamic-rule-matches? rule invocation))
                    ) ;lambda
              (sh-guard-policy-rules policy)
            ) ;filter
          ) ;map
        ) ;lambda
        invocations
      ) ;append-map
    ) ;define

    (define (same-priority? priority violation)
      (= priority (sh-guard-violation-priority violation))
    ) ;define

    (define (sh-guard-decide-invocations invocations policy)
      (let ((config-error (sh-guard-policy-config-error policy)))
        (if config-error
          (make-sh-guard-block config-error "config.error")
          (let ((violations (sh-guard-match-invocations invocations policy)))
            (if (null? violations)
              (make-sh-guard-allow)
              (let* ((priority (apply max (map sh-guard-violation-priority violations)))
                     (selected (filter (lambda (v) (same-priority? priority v)) violations))
                     (blocked
                       (filter (lambda (v) (eq? (sh-guard-violation-effect v) 'block)) selected)
                     ) ;blocked
                    ) ;
                (make-sh-guard-decision (if (pair? blocked) 'block 'allow)
                  (if (pair? blocked) 'forbidden 'none)
                  violations
                  #f
                ) ;make-sh-guard-decision
              ) ;let*
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
