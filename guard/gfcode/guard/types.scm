;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard types)
  (import (scheme base))
  (export make-sh-guard-policy sh-guard-policy? sh-guard-policy-rules
    sh-guard-policy-config-error make-sh-guard-rule sh-guard-rule?
    sh-guard-rule-id sh-guard-rule-effect sh-guard-rule-priority
    sh-guard-rule-command sh-guard-rule-args sh-guard-rule-subcommand
    sh-guard-rule-required-options sh-guard-rule-forbidden-options
    sh-guard-rule-dynamic-args sh-guard-rule-reason sh-guard-rule-tool
    sh-guard-rule-path-prefix sh-guard-rule-path-prefix-negate
    make-sh-guard-violation sh-guard-violation? sh-guard-violation-rule-id
    sh-guard-violation-effect sh-guard-violation-priority
    sh-guard-violation-reason sh-guard-violation-command
    sh-guard-violation-dynamic? make-sh-guard-decision sh-guard-decision?
    sh-guard-decision-effect sh-guard-decision-risk sh-guard-decision-violations
    sh-guard-decision-parse-error make-sh-guard-allow make-sh-guard-block
    make-sh-guard-permission sh-guard-permission? sh-guard-permission-kind
    sh-guard-permission-path sh-guard-permission-entry?
  ) ;export
  (begin

    (define-record-type <sh-guard-policy>
      (make-sh-guard-policy rules config-error)
      sh-guard-policy?
      (rules sh-guard-policy-rules)
      (config-error sh-guard-policy-config-error)
    ) ;define-record-type

    (define-record-type <sh-guard-rule>
      (make-sh-guard-rule id effect priority command args subcommand
        required-options forbidden-options dynamic-args reason tool path-prefix
        path-prefix-negate
      ) ;make-sh-guard-rule
      sh-guard-rule?
      (id sh-guard-rule-id)
      (effect sh-guard-rule-effect)
      (priority sh-guard-rule-priority)
      (command sh-guard-rule-command)
      (args sh-guard-rule-args)
      (subcommand sh-guard-rule-subcommand)
      (required-options sh-guard-rule-required-options)
      (forbidden-options sh-guard-rule-forbidden-options)
      (dynamic-args sh-guard-rule-dynamic-args)
      (reason sh-guard-rule-reason)
      (tool sh-guard-rule-tool)
      (path-prefix sh-guard-rule-path-prefix)
      (path-prefix-negate sh-guard-rule-path-prefix-negate)
    ) ;define-record-type

    (define-record-type <sh-guard-violation>
      (make-sh-guard-violation rule-id effect priority reason command dynamic?)
      sh-guard-violation?
      (rule-id sh-guard-violation-rule-id)
      (effect sh-guard-violation-effect)
      (priority sh-guard-violation-priority)
      (reason sh-guard-violation-reason)
      (command sh-guard-violation-command)
      (dynamic? sh-guard-violation-dynamic?)
    ) ;define-record-type

    (define-record-type <sh-guard-decision>
      (make-sh-guard-decision effect risk violations parse-error)
      sh-guard-decision?
      (effect sh-guard-decision-effect)
      (risk sh-guard-decision-risk)
      (violations sh-guard-decision-violations)
      (parse-error sh-guard-decision-parse-error)
    ) ;define-record-type

    (define-record-type <sh-guard-permission>
      (make-sh-guard-permission kind path entry?)
      sh-guard-permission?
      (kind sh-guard-permission-kind)
      (path sh-guard-permission-path)
      (entry? sh-guard-permission-entry?)
    ) ;define-record-type

    (define (make-sh-guard-allow)
      (make-sh-guard-decision 'allow 'none '() #f)
    ) ;define

    (define (make-sh-guard-block reason . maybe-rule-id)
      (let ((rule-id (if (pair? maybe-rule-id) (car maybe-rule-id) "internal.block")))
        (make-sh-guard-decision 'block
          'forbidden
          (list (make-sh-guard-violation rule-id 'block 0 reason #f #f))
          #f
        ) ;make-sh-guard-decision
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
