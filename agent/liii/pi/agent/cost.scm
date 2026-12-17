;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi agent cost)
  (import (scheme base)
    (liii json)
    (liii list)
    (liii pi ai config runtime)
    (liii pi ai cost)
    (liii pi ai message)
    (liii pi agent tools)
    (liii pi agent tools-compat)
  ) ;import
  (export pi-agent-attach-cost
    pi-agent-session-cost-summary
    pi-agent-carry-last-usage
  ) ;export
  (begin

    (define (%usage-has-tokens? usage)
      (and (pair? usage)
        (let loop
          ((rest usage))
          (and (pair? rest)
            (or
              (and (pair? (car rest))
                (or (memq (caar rest) '(input output totalTokens total cacheRead
                                         cacheWrite))
                  (member (caar rest)
                    '("input" "output" "totalTokens" "total" "cacheRead"
                      "cacheWrite")
                  ) ;member
                ) ;or
                (number? (cdar rest))
                (> (cdar rest) 0)
              ) ;and
              (loop (cdr rest))
            ) ;or
          ) ;and
        ) ;let
      ) ;and
    ) ;define

    (define (%last-known-usage msgs)
      (let loop
        ((rest (reverse msgs)))
        (cond ((null? rest) #f)
              ((and (pi-assistant-message? (car rest))
                 (%usage-has-tokens? (pi-assistant-message-usage (car rest)))
               ) ;and
               (pi-assistant-message-usage (car rest))
              ) ;
              ((and (pair? (car rest))
                 (%usage-has-tokens? (pi-agent-assoc-val 'usage "usage" (car rest) '()))
               ) ;and
               (pi-agent-assoc-val 'usage "usage" (car rest) '())
              ) ;
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-agent-carry-last-usage resp msgs)
      (let* ((usage (if (pi-assistant-message? resp)
                      (pi-assistant-message-usage resp)
                      (and (pair? resp) (pi-agent-assoc-val 'usage "usage" resp #f))
                    ) ;if
             ) ;usage
             (last (and (not (%usage-has-tokens? usage)) (%last-known-usage msgs)))
            ) ;
        (cond ((not last) resp)
              ((pi-assistant-message? resp)
               (pi-assistant-message (pi-assistant-message-content resp)
                 :stop-reason   (pi-assistant-message-stop-reason resp)
                 :error-message (pi-assistant-message-error-message resp)
                 :error-code    (pi-assistant-message-error-code resp)
                 :usage         last
                 :timestamp     (pi-assistant-message-timestamp resp)
                 :provider      (pi-assistant-message-provider resp)
                 :model         (pi-assistant-message-model resp)
                 :api           (pi-assistant-message-api resp)
               ) ;pi-assistant-message
              ) ;
              ((pair? resp)
               (append
                 (remove
                   (lambda (x) (and (pair? x) (or (eq? (car x) 'usage) (equal? (car x) "usage"))))
                   resp
                 ) ;remove
                 (list (cons 'usage last))
               ) ;append
              ) ;
              (else resp)
        ) ;cond
      ) ;let*
    ) ;define

    (define (pi-agent-attach-cost resp config)
      (if (not (or (pair? resp) (pi-assistant-message? resp)))
        resp
        (let* ((u (if (pi-assistant-message? resp)
                    (pi-assistant-message-usage resp)
                    (pi-agent-assoc-val 'usage "usage" resp #f)
                  ) ;if
               ) ;u
               (provider (pi-cfg-ref config 'provider "google"))
               (model-id (pi-cfg-ref config 'model-id ""))
               (models-store (pi-cfg-ref config 'models-store '()))
              ) ;
          (if (not (pair? u))
            resp
            (let* ((cost-rates (pi-model-cost provider model-id models-store))
                   (cost (pi-calculate-cost cost-rates u))
                   (new-u
                     (append
                       (remove
                         (lambda (x) (or (eq? (car x) 'cost) (equal? (car x) "cost")))
                         u
                       ) ;remove
                       (list (cons 'cost cost))
                     ) ;append
                   ) ;new-u
                  ) ;
              (if (pi-assistant-message? resp)
                (pi-assistant-message (pi-assistant-message-content resp)
                  :stop-reason   (pi-assistant-message-stop-reason resp)
                  :error-message (pi-assistant-message-error-message resp)
                  :error-code    (pi-assistant-message-error-code resp)
                  :usage         new-u
                  :timestamp     (pi-assistant-message-timestamp resp)
                  :provider      (pi-assistant-message-provider resp)
                  :model         (pi-assistant-message-model resp)
                  :api           (pi-assistant-message-api resp)
                ) ;pi-assistant-message
                (append
                  (remove
                    (lambda (x) (or (eq? (car x) 'usage) (equal? (car x) "usage")))
                    resp
                  ) ;remove
                  (list (cons 'usage new-u))
                ) ;append
              ) ;if
            ) ;let*
          ) ;if
        ) ;let*
      ) ;if
    ) ;define

    (define (pi-agent-session-cost-summary msgs config)
      (let* ((provider (pi-cfg-ref config 'provider "google"))
             (model-id (pi-cfg-ref config 'model-id ""))
             (models-store (pi-cfg-ref config 'models-store '()))
             (cost-rates (pi-model-cost provider model-id models-store))
            ) ;
        (pi-summarize-session-cost cost-rates
          (filter pair?
            (map
              (lambda (raw)
                (let ((m (%maybe-json-msg raw)))
                  (cond ((pi-assistant-message? m) (pi-assistant-message-usage m))
                        ((and (pair? m) (equal? (pi-agent-assoc-val 'role "role" m #f) "assistant"))
                         (pi-agent-assoc-val 'usage "usage" m #f)
                        ) ;
                        (else #f)
                  ) ;cond
                ) ;let
              ) ;lambda
              msgs
            ) ;map
          ) ;filter
        ) ;pi-summarize-session-cost
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
