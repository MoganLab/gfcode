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

    (define (%original-model base-cfg ctx)
      (let* ((getter (%ctx-extra ctx 'get-request-model))
             (model
               (and (procedure? getter) (catch #t (lambda () (getter)) (lambda args #f)))
             ) ;model
            ) ;
        (if (and (pair? model) (string? (car model)) (string? (cdr model)))
          model
          (let ((p (pi-cfg-ref base-cfg 'provider)) (m (pi-cfg-ref base-cfg 'model-id)))
            (and (string? p) (string? m) (cons p m))
          ) ;let
        ) ;if
      ) ;let*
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

    (define (%isolate-model chain-id ui restorer original thunk)
      (dynamic-wind (lambda () (when chain-id (%ui-call ui 'model-override "all-in-one" chain-id)))
        thunk
        (lambda ()
          (%ui-call ui 'model-override #f #f)
          (when (and (procedure? restorer) (pair? original))
            (restorer (car original) (cdr original))
          ) ;when
        ) ;lambda
      ) ;dynamic-wind
    ) ;define

    (define (make-review-model-hooks base-cfg ctx)
      (let* ((original (%original-model base-cfg ctx))
             (chain-id (review-default-chain (pi-cfg-config-dir base-cfg)))
             (base-prepare (pi-cfg-ref base-cfg 'prepare-request))
             (ui (%ctx-extra ctx 'ui))
             (r (and (list? ctx) (assq 'model-restorer ctx)))
             (restorer (and r (cdr r)))
             (last-base #f)
             (manual? #f)
            ) ;
        (list
          (cons 'prepare
            (lambda (req-cfg)
              (let* ((eff (if (procedure? base-prepare) (base-prepare req-cfg) req-cfg))
                     (cur (cons (pi-cfg-ref eff 'provider) (pi-cfg-ref eff 'model-id)))
                    ) ;
                (cond ((not last-base) (set! last-base cur))
                      ((not (equal? last-base cur))
                       (set! last-base cur)
                       (unless manual?
                         (set! manual? #t)
                         (%ui-call ui 'model-override #f #f)
                       ) ;unless
                      ) ;
                ) ;cond
                (if (and chain-id (not manual?)) (%best-config eff chain-id) eff)
              ) ;let*
            ) ;lambda
          ) ;cons
          (cons 'isolate
            (lambda (thunk) (%isolate-model chain-id ui restorer original thunk))
          ) ;cons
        ) ;list
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
