;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode code-review flow)
  (import (scheme base)
    (scheme write)
    (liii base)
    (liii list)
    (liii string)
    (liii pi ai abort)
    (liii pi code cli args query)
    (liii pi code modes flow)
    (liii pi code modes output)
    (liii pi code modes verbose)
    (gfcode code-review auto-fix)
    (gfcode code-review fix)
    (gfcode code-review request)
    (gfcode code-review response)
    (gfcode code-review format)
    (gfcode code-review policy)
    (gfcode code-review prompt)
    (gfcode code-review parse)
    (gfcode code-review result)
  ) ;import
  (export run-code-review-flow run-code-review-auto)
  (begin

    (define %no-files-text
      "No changed files found. Specify file paths or make some changes first."
    ) ;define

    (define (%print-review-result result)
      (cond ((review-error? result) (display-stderr (review-error-message result)) 1)
            (else (display (pi-format-review-findings (review-ok-findings result)))
              (newline)
              0
            ) ;else
      ) ;cond
    ) ;define

    (define (%run-fallback review-parsed rcfg request result)
      (display-stderr (string-append "Structured review failed: "
                        (review-error-message result)
                        "; retrying with fallback prompt."
                      ) ;string-append
      ) ;display-stderr
      (%print-review-result (run-session-flow review-parsed
                              rcfg
                              (pi-build-fallback-prompt (review-session-request-records request))
                              #f
                              pi-code-review-response
                            ) ;run-session-flow
      ) ;%print-review-result
    ) ;define

    (define (%run-review-default review-parsed rcfg prompt mode request)
      (let* ((emit (if (eq? mode 'verbose) (make-verbose-emitter) #f))
             (result (run-session-flow review-parsed rcfg prompt emit pi-code-review-response)
             ) ;result
            ) ;
        (if (review-error? result)
          (%run-fallback review-parsed rcfg request result)
          (%print-review-result result)
        ) ;if
      ) ;let*
    ) ;define

    (define (run-code-review-flow parsed cfg mode)
      (pi-review-with-guard-policy
        (lambda ()
          (let ((request (pi-prepare-code-review parsed cfg)))
            (if (review-no-files? request)
              (begin
                (if (eq? mode 'json)
                  (display-stderr %no-files-text)
                  (begin
                    (display %no-files-text)
                    (newline)
                  ) ;begin
                ) ;if
                0
              ) ;begin
              (let ((notice (review-session-request-notice request)))
                (when notice
                  (display-stderr notice)
                ) ;when
                (let ((review-parsed (pi-code-review-parsed parsed))
                      (prompt (review-session-request-prompt request))
                     ) ;
                  (if (eq? mode 'json)
                    (run-session-flow review-parsed cfg prompt emit-json-event (lambda _ 0))
                    (%run-review-default review-parsed cfg prompt mode request)
                  ) ;if
                ) ;let
              ) ;let
            ) ;if
          ) ;let
        ) ;lambda
      ) ;pi-review-with-guard-policy
    ) ;define

    (define (%auto-review-session review-emit)
      (lambda (round review-parsed review-cfg request)
        (let* ((review-parsed (pi-args-set review-parsed 'no-session #t))
               (result (run-session-flow review-parsed
                         review-cfg
                         (review-session-request-prompt request)
                         review-emit
                         pi-code-review-response
                         #f
                         '()
                         #f
                       ) ;run-session-flow
               ) ;result
              ) ;
          (if (not (review-error? result))
            result
            (begin
              (display-stderr (string-append "Structured review failed: "
                                (review-error-message result)
                                "; retrying with fallback prompt.\n"
                              ) ;string-append
              ) ;display-stderr
              (run-session-flow review-parsed
                review-cfg
                (pi-build-fallback-prompt (review-session-request-records request))
                review-emit
                pi-code-review-response
                #f
                '()
                #f
              ) ;run-session-flow
            ) ;begin
          ) ;if
        ) ;let*
      ) ;lambda
    ) ;define

    (define (%auto-cli-report kind payload)
      (if (eq? kind 'review)
        (begin
          (display (pi-format-review-findings (review-ok-findings payload)))
          (newline)
        ) ;begin
        (begin
          (display-stderr (string-append payload "\n"))
        ) ;begin
      ) ;if
    ) ;define

    (define (%auto-fix-parsed parsed)
      (let loop
        ((keys '(code-review system-prompt review-ref staged messages no-skills))
         (res parsed)
        ) ;
        (if (null? keys)
          res
          (loop (cdr keys)
            (pi-args-set res (car keys) (if (eq? (car keys) 'messages) '() #f))
          ) ;loop
        ) ;if
      ) ;let
    ) ;define

    (define (%default-run-fix fix-parsed cfg fix-emit session-file)
      (lambda (round prompt)
        (let ((res (run-session-flow fix-parsed
                     cfg
                     prompt
                     fix-emit
                     pi-code-review-fix-response
                     session-file
                     '()
                     #f
                   ) ;run-session-flow
              ) ;res
             ) ;
          (and (review-ok? res) (not (pi-aborted?)))
        ) ;let
      ) ;lambda
    ) ;define

    (define (%parse-error-findings? result)
      (and (review-ok? result)
        (any (lambda (f) (equal? (pi-review-finding-category f) "parse-error"))
          (review-ok-findings result)
        ) ;any
      ) ;and
    ) ;define

    (define (%auto-stop-reason result)
      (cond ((review-error? result) (review-error-message result))
            ((%parse-error-findings? result)
             "Auto-fix stopped: review output was not structured JSON."
            ) ;
            (else "Auto-fix stopped by user abort.")
      ) ;cond
    ) ;define

    (define (%auto-next-selection report round result)
      (let ((selection (and (review-ok? result) (pi-review-auto-selection (review-ok-findings result)))
            ) ;selection
           ) ;
        (cond
         ((not selection)
          (report 'info
            (string-append "Auto-fix complete: no CRITICAL or HIGH findings remaining (reviews: "
              (number->string round)
              ")."
            ) ;string-append
          ) ;report
          #f
         ) ;
         ((> round PI_REVIEW_MAX_AUTO_FIXES)
          (report 'info (pi-review-auto-limit-notice PI_REVIEW_MAX_AUTO_FIXES))
          #f
         ) ;
         (else selection)
        ) ;cond
      ) ;let
    ) ;define

    (define (%report-review-and-check report round result decide)
      (report 'review result)
      (let ((decision (and (procedure? decide) (decide round result))))
        (cond ((eq? decision 'rerun-review) 'rerun-review)
              ((eq? decision 'manual) 'switch-manual)
              (else (%auto-next-selection report round result))
        ) ;cond
      ) ;let
    ) ;define

    (define (%handle-auto-step report isolate run-review parsed review-cfg round
              request decide
            ) ;%handle-auto-step
      (let ((result
              (isolate (lambda () (run-review round (pi-code-review-parsed parsed) review-cfg request))
              ) ;isolate
            ) ;result
           ) ;
        (cond ((or (review-error? result) (%parse-error-findings? result) (pi-aborted?))
               (report 'error (%auto-stop-reason result))
               'stop-error
              ) ;
              (else (%report-review-and-check report round result decide))
        ) ;cond
      ) ;let
    ) ;define

    (define (%run-auto-iterations prepare parsed cfg round paths request run-one
              fix-iteration-fn
            ) ;%run-auto-iterations
      (let ((selection (run-one round request)))
        (cond ((eq? selection 'stop-error) 1)
              ((eq? selection 'switch-manual) 0)
              ((eq? selection 'rerun-review) 'rerun-review)
              ((not (pair? selection)) 0)
              (else
                (if (not (fix-iteration-fn round selection))
                  (begin
                    (run-one 'error-msg
                      "Auto-fix stopped because the fix session failed or was aborted."
                    ) ;run-one
                    1
                  ) ;begin
                  (let ((next (prepare parsed cfg)))
                    (if (review-no-files? next)
                      (begin
                        (run-one 'empty-result #f)
                        0
                      ) ;begin
                      (%run-auto-iterations prepare
                        parsed
                        cfg
                        (+ round 1)
                        paths
                        next
                        run-one
                        fix-iteration-fn
                      ) ;%run-auto-iterations
                    ) ;if
                  ) ;let
                ) ;if
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define* (run-code-review-auto parsed
               cfg
               (review-cfg #f)
               (isolate pi-review-with-guard-policy)
               (review-emit #f)
               (fix-emit #f)
               (session-file #f)
               (report %auto-cli-report)
               (prepare pi-prepare-code-review)
               (run-review #f)
               (run-fix #f)
               (run-fix-round #f)
               (decide #f)
             ) ;run-code-review-auto
      (let ((initial (prepare parsed cfg)))
        (if (review-no-files? initial)
          (begin
            (report 'info %no-files-text)
            0
          ) ;begin
          (let* ((rcfg (or review-cfg cfg))
                 (review-fn (or run-review (%auto-review-session review-emit)))
                 (fix-fn (or run-fix
                           (%default-run-fix (%auto-fix-parsed parsed) cfg fix-emit session-file)
                         ) ;or
                 ) ;fix-fn
                 (fix-iteration-fn
                   (if (procedure? run-fix-round)
                     (lambda (round selection) (run-fix-round round selection fix-fn))
                     (lambda (round selection) (fix-fn round (pi-review-fix-prompt selection)))
                   ) ;if
                 ) ;fix-iteration-fn
                 (run-one
                   (lambda (round request)
                     (cond ((eq? round 'error-msg) (report 'error request))
                           ((eq? round 'empty-result)
                            (report 'review (make-review-ok '()))
                            (report 'info %no-files-text)
                           ) ;
                           (else (%handle-auto-step report isolate review-fn parsed rcfg round request decide)
                           ) ;else
                     ) ;cond
                   ) ;lambda
                 ) ;run-one
                ) ;
            (%run-auto-iterations prepare
              parsed
              cfg
              1
              (review-session-request-paths initial)
              initial
              run-one
              fix-iteration-fn
            ) ;%run-auto-iterations
          ) ;let*
        ) ;if
      ) ;let
    ) ;define*

  ) ;begin
) ;define-library
