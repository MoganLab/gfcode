;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard policy)
  (import (scheme base)
    (scheme char)
    (liii list)
    (liii path)
    (liii string)
    (srfi srfi-13)
    (gfcode guard types)
    (gfcode guard workspace)
    (gfcode guard path-match)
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
      (let ((entry (assq key invocation)))
        (if entry (cdr entry) #f)
      ) ;let
    ) ;define

    (define (invocation-tool invocation)
      (let ((tool (invocation-field invocation 'tool)))
        (if (string? tool) tool "bash")
      ) ;let
    ) ;define

    (define (display-command invocation)
      (string-append
        (let ((command (invocation-field invocation 'command)))
          (if (string? command) command "<unknown>")
        ) ;let
        (let loop
          ((args (invocation-field invocation 'args)) (result ""))
          (if (not (pair? args))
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
        (cond ((not (pair? rest)) #f)
              ((not (string? (car rest))) #f)
              ((string=? (car rest) "--") #f)
              ((option-present? (car rest) option) #t)
              ((and (string-prefix? "-" (car rest))
                 (not (string-prefix? "--" (car rest)))
                 (>= (string-length option) 2)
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
            ((not (pair? actual)) #f)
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
            (cond ((not (pair? rest)) #f)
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

    (define (any-command? command)
      (or (not (string? command)) (string=? command "*"))
    ) ;define

    (define (matches-tool? rule invocation)
      (let ((expected (sh-guard-rule-tool rule)))
        (or (not (string? expected)) (string=? expected (invocation-tool invocation)))
      ) ;let
    ) ;define

    (define (matches-command? rule invocation)
      (let ((expected (sh-guard-rule-command rule))
            (actual (invocation-field invocation 'command))
           ) ;
        (or (any-command? expected)
          (and (string? actual)
            (string=? (sh-guard-canonical-command actual)
              (sh-guard-canonical-command expected)
            ) ;string=?
          ) ;and
        ) ;or
      ) ;let
    ) ;define

    (define %no-target 'no-write-target)

    (define (prepare-rule rule cwd)
      (let ((prefix (sh-guard-rule-path-prefix rule)))
        (if (string? prefix)
          (cons* rule
            (prefix-path prefix cwd)
            (if (sh-guard-rule-path-prefix-negate rule)
              (sh-guard-extra-workspace-prefixes (lambda (d) (or (physical-path d cwd) (resolve-against d cwd)))
              ) ;sh-guard-extra-workspace-prefixes
              '()
            ) ;if
          ) ;cons*
          (cons* rule #f '())
        ) ;if
      ) ;let
    ) ;define

    (define (prepare-invocation invocation cwd)
      (let ((target (invocation-field invocation 'write-target)))
        (cond ((eq? target 'unknown-write-target) (cons invocation #f))
              ((and (pair? target) (eq? (car target) 'entry) (string? (cdr target)))
               (cons invocation
                 (resolve-entry-against (normalize-windows-permission-path (cdr target)) cwd)
               ) ;cons
              ) ;
              ((not (string? target)) (cons invocation %no-target))
              (else (cons invocation (physical-path (normalize-windows-permission-path target) cwd))
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (prepare-all prepare items cwd)
      (let loop
        ((rest items) (acc '()))
        (if (null? rest)
          (reverse acc)
          (loop (cdr rest) (cons (prepare (car rest) cwd) acc))
        ) ;if
      ) ;let
    ) ;define

    (define (matches-path? rule prefix extra-prefixes target)
      (cond ((not prefix) #t)
            ((eq? target %no-target) #f)
            ((not target) (eq? (sh-guard-rule-effect rule) 'block))
            (else
              (let ((within?
                      (or (parts-prefix? (path-parts prefix) (path-parts target))
                        (any (lambda (ep) (parts-prefix? (path-parts ep) (path-parts target)))
                          extra-prefixes
                        ) ;any
                      ) ;or
                    ) ;within?
                   ) ;
                (if (sh-guard-rule-path-prefix-negate rule) (not within?) within?)
              ) ;let
            ) ;else
      ) ;cond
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

    (define (matches? rule invocation prefix extra-prefixes target)
      (and (matches-tool? rule invocation)
        (matches-command? rule invocation)
        (matches-path? rule prefix extra-prefixes target)
        (static-conditions-match? rule invocation)
        (or (not (invocation-field invocation 'dynamic-args?))
          (string=? (sh-guard-rule-dynamic-args rule) "block")
        ) ;or
      ) ;and
    ) ;define

    (define (dynamic-rule-matches? rule invocation prefix extra-prefixes target)
      (and (matches-tool? rule invocation)
        (matches-command? rule invocation)
        (matches-path? rule prefix extra-prefixes target)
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

    (define (%match-invocation-groups invocations policy . opt-cwd)
      (let* ((cwd (if (pair? opt-cwd) (car opt-cwd) "."))
             (prepared-rules (prepare-all prepare-rule (sh-guard-policy-rules policy) cwd))
             (prepared-invocations (prepare-all prepare-invocation invocations cwd))
            ) ;
        (map
          (lambda (entry)
            (let ((invocation (car entry)) (target (cdr entry)))
              (map (lambda (rule-entry) (rule->violation (car rule-entry) invocation))
                (filter
                  (lambda (rule-entry)
                    (or (matches? (car rule-entry)
                          invocation
                          (cadr rule-entry)
                          (cddr rule-entry)
                          target
                        ) ;matches?
                      (dynamic-rule-matches? (car rule-entry)
                        invocation
                        (cadr rule-entry)
                        (cddr rule-entry)
                        target
                      ) ;dynamic-rule-matches?
                    ) ;or
                  ) ;lambda
                  prepared-rules
                ) ;filter
              ) ;map
            ) ;let
          ) ;lambda
          prepared-invocations
        ) ;map
      ) ;let*
    ) ;define

    (define (sh-guard-match-invocations invocations policy . opt-cwd)
      (apply append (apply %match-invocation-groups invocations policy opt-cwd))
    ) ;define

    (define (same-priority? priority violation)
      (= priority (sh-guard-violation-priority violation))
    ) ;define

    (define (group-blocked? violations)
      (if (null? violations)
        #f
        (let* ((priority (apply max (map sh-guard-violation-priority violations)))
               (selected (filter (lambda (v) (same-priority? priority v)) violations))
              ) ;
          (pair?
            (filter (lambda (v) (eq? (sh-guard-violation-effect v) 'block)) selected)
          ) ;pair?
        ) ;let*
      ) ;if
    ) ;define

    (define (any-group-blocked? groups)
      (let loop
        ((rest groups))
        (cond ((null? rest) #f)
              ((group-blocked? (car rest)) #t)
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (sh-guard-decide-invocations invocations policy . opt-cwd)
      (let ((config-error (sh-guard-policy-config-error policy)))
        (if config-error
          (make-sh-guard-block config-error "config.error")
          (let* ((groups (apply %match-invocation-groups invocations policy opt-cwd))
                 (violations (apply append groups))
                 (blocked (any-group-blocked? groups))
                ) ;
            (if (null? violations)
              (make-sh-guard-allow)
              (make-sh-guard-decision (if blocked 'block 'allow)
                (if blocked 'forbidden 'none)
                violations
                #f
              ) ;make-sh-guard-decision
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
