;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode code-review model)
  (export review-default-chain make-review-model-hooks)
  (import (scheme base)
    (liii list)
    (liii pi code config)
    (liii pi code all-in-one loader)
    (liii pi code all-in-one types)
    (liii pi code core extensions)
  ) ;import
  (begin

    (define (review-default-chain dir)
      (let ((cfg
              (and dir (catch #t (lambda () (all-in-one-load-config dir)) (lambda args #f)))
            ) ;cfg
           ) ;
        (let ((chain
                (and cfg
                  (find (lambda (c) (equal? (chain-def-id c) "best")) (all-in-one-cfg-chains cfg))
                ) ;and
              ) ;chain
             ) ;
          (and chain (pair? (chain-def-nodes chain)) "best")
        ) ;let
      ) ;let
    ) ;define

    (define (%ctx-extra ctx key)
      (let* ((entry (and (list? ctx) (assq 'extension-context ctx)))
             (ext (and entry (cdr entry)))
             (extra (and (extension-context? ext) (extension-context-extra ext)))
             (item (and (pair? extra) (assq key extra)))
            ) ;
        (and item (cdr item))
      ) ;let*
    ) ;define

    (define (%entry-model-orig entry-model base-cfg)
      (cond
       ((and (pair? entry-model)
          (string? (car entry-model))
          (or (and (pair? (cdr entry-model)) (string? (cadr entry-model)))
            (string? (cdr entry-model))
          ) ;or
        ) ;and
        (cons (car entry-model)
          (if (pair? (cdr entry-model)) (cadr entry-model) (cdr entry-model))
        ) ;cons
       ) ;
       (else
         (let ((p (pi-cfg-ref base-cfg 'provider)) (m (pi-cfg-ref base-cfg 'model-id)))
           (and (string? p) (string? m) (cons p m))
         ) ;let
       ) ;else
      ) ;cond
    ) ;define

    (define (%best-config cfg chain-id)
      (pi-cfg-merge cfg
        (list '(provider . "all-in-one")
          '(provider-api . "all-in-one")
          (cons 'model-id chain-id)
          '(model-meta . #f)
          '(supports-thinking . #t)
          '(api-key . #f)
          '(headers)
          '(proxy-url . #f)
        ) ;list
      ) ;pi-cfg-merge
    ) ;define

    (define (%ui-call ui key . args)
      (when (procedure? ui)
        (apply ui key args)
      ) ;when
    ) ;define

    (define (make-review-model-hooks base-cfg ctx)
      (let ((original
              (%entry-model-orig
                (let ((em (and (list? ctx) (assq 'entry-model ctx))))
                  (and em (cdr em))
                ) ;let
                base-cfg
              ) ;%entry-model-orig
            ) ;original
            (chain-id (review-default-chain (pi-cfg-config-dir base-cfg)))
            (base-prepare (pi-cfg-ref base-cfg 'prepare-request))
            (ui (%ctx-extra ctx 'ui))
            (r (and (list? ctx) (assq 'model-restorer ctx)))
            (manual? #f)
            (override-active? #f)
            (restored? #f)
           ) ;
        (let ((restorer (and r (cdr r))))
          (define (show-best! active?)
            (when (and (not active?) override-active?)
              (set! override-active? #f)
              (%ui-call ui 'model-override #f #f)
            ) ;when
            (when (and active? (not override-active?) chain-id (not manual?))
              (set! override-active? #t)
              (%ui-call ui 'model-override "all-in-one" chain-id)
            ) ;when
          ) ;define
          (list
            (cons 'prepare
              (lambda (req-cfg)
                (let ((eff (if (procedure? base-prepare) (base-prepare req-cfg) req-cfg)))
                  (if (and chain-id (not manual?)) (%best-config eff chain-id) eff)
                ) ;let
              ) ;lambda
            ) ;cons
            (cons 'isolate
              (lambda (thunk)
                (dynamic-wind (lambda () (show-best! #t)) thunk (lambda () (show-best! #f)))
              ) ;lambda
            ) ;cons
            (cons 'restore
              (lambda ()
                (unless restored?
                  (set! restored? #t)
                  (show-best! #f)
                  (when (and (procedure? restorer) (pair? original))
                    (restorer (car original) (cdr original))
                  ) ;when
                ) ;unless
              ) ;lambda
            ) ;cons
            (cons 'sink (lambda () (set! manual? #t) (show-best! #f)))
          ) ;list
        ) ;let
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
