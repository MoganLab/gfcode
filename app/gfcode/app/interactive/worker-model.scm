;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;;
;; 模型选择与请求前刷新逻辑：独立于 jobs-chan 的“最新请求选择”通道，
;; 在每次新 Provider 请求前解析最新选择并派生完整 effective-cfg。
;; 把该逻辑独立出来避免继续膨胀已接近 450 行上限的 worker.scm。
(define-library (gfcode app interactive worker-model)
  (import (scheme base)
    (scheme write)
    (liii go)
    (liii list)
    (liii string)
    (liii pi ai config model-metadata)
    (liii pi code config)
    (liii pi code config request-model)
  ) ;import
  (export %cfg-context-window %worker-assert-cred! pi-make-effective-cfg-box
    pi-effective-cfg-ref pi-effective-cfg-set! pi-worker-make-prepare-request
    pi-worker-apply-selection pi-worker-merge-model
  ) ;export
  (begin

    (define (%cfg-context-window cfg)
      (let ((meta (pi-cfg-ref cfg 'model-meta)))
        (cond ((pi-model-metadata? meta) (pi-model-metadata-context-window meta))
              ((pair? meta) (cdr (or (assoc 'context-window meta) '(window . #f))))
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (%worker-assert-cred! cfg)
      (%assert-request-model! cfg)
      (let ((m (pi-missing-credential-msg cfg)))
        (when m
          (error 'credential-error m)
        ) ;when
      ) ;let
    ) ;define

    (define (pi-make-effective-cfg-box initial-cfg)
      (vector initial-cfg)
    ) ;define

    (define (pi-effective-cfg-ref box)
      (vector-ref box 0)
    ) ;define

    (define (pi-effective-cfg-set! box cfg)
      (vector-set! box 0 cfg)
    ) ;define

    (define (pi-worker-apply-selection base-cfg selection parsed)
      (let* ((provider (car selection))
             (model-id (cadr selection))
             (tl (caddr selection))
             (explicit? (if (>= (length selection) 4) (cadddr selection) #f))
             (cfg-tl
               (pi-cfg-merge base-cfg
                 (list (cons 'thinking-level tl)
                   (cons 'thinking-level-explicit? (if explicit? #t #f))
                 ) ;list
               ) ;pi-cfg-merge
             ) ;cfg-tl
            ) ;
        (pi-derive-request-model cfg-tl provider model-id parsed)
      ) ;let*
    ) ;define

    (define (pi-worker-merge-model cfg provider model-id)
      (pi-derive-request-model cfg provider model-id)
    ) ;define

    (define (%drain-last-selection chan)
      (let loop
        ((last #f))
        (let ((v (catch #t (lambda () (chan-try-recv! chan #f)) (lambda args #f))))
          (if (and v (pair? v)) (loop v) last)
        ) ;let
      ) ;let
    ) ;define

    (define (pi-worker-make-prepare-request eff-box request-selection-chan parsed)
      (lambda (cfg)
        (let* ((selection (%drain-last-selection request-selection-chan))
               (base (pi-effective-cfg-ref eff-box))
               (effective (if (pair? selection) (pi-worker-apply-selection base selection parsed) base)
               ) ;effective
               (emit (pi-cfg-ref cfg 'emit-extension-event))
               (sink (pi-cfg-ref cfg 'model-select-sink #f))
               (selected? (and selection (memq 'model_select selection)))
              ) ;
          (%assert-request-model! effective)
          (pi-effective-cfg-set! eff-box effective)
          (when (and selected? (procedure? sink))
            (sink)
          ) ;when
          (when (and selected? (procedure? emit))
            (emit 'model_select
              (list (cons 'provider (car selection)) (cons 'model-id (cadr selection)))
            ) ;emit
          ) ;when
          effective
        ) ;let*
      ) ;lambda
    ) ;define

  ) ;begin
) ;define-library
