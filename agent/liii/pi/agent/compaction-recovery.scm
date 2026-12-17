;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
(define-library (liii pi agent compaction-recovery)
  (import (scheme base) (liii string) (liii pi ai message))
  (export pi-request-with-overflow-recovery)
  (begin
    (define (pi-request-with-overflow-recovery request-fn compaction context-box)
      (lambda (provider config msgs system-prompt tools on-event timeout)
        (let* ((response (request-fn provider config msgs system-prompt tools on-event timeout)
               ) ;response
               (overflow? (and (pi-assistant-message? response)
                            (equal? (pi-assistant-message-error-code response) "context_length_exceeded")
                          ) ;and
               ) ;overflow?
               (retry
                 (if (list? compaction)
                   (cdr (or (assoc 'overflow-compactor compaction) '(#f . #f)))
                   #f
                 ) ;if
               ) ;retry
              ) ;
          (if (and overflow? (procedure? retry))
            (let ((smaller (catch #t (lambda () (retry msgs)) (lambda args #f))))
              (if (and (list? smaller) (pair? smaller) (not (equal? smaller msgs)))
                (begin
                  (when (vector? context-box)
                    (vector-set! context-box 0 smaller)
                  ) ;when
                  (request-fn provider config smaller system-prompt tools on-event timeout)
                ) ;begin
                response
              ) ;if
            ) ;let
            response
          ) ;if
        ) ;let*
      ) ;lambda
    ) ;define
  ) ;begin
) ;define-library
