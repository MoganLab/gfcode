;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
;;

;; 并行执行段与第一阶段批次分发协议（#1424 part1）的桥接。注入的
;; runner 只接收 ready 条目；分发层保留 blocked/skipped 的预落定结果，
;; 避免跳过项被再次执行。未注入 runner 时保留父进程内顺序回退。
(define-library (liii pi agent tools-parallel)
  (import (scheme base)
    (liii list)
    (liii pi ai abort)
    (liii pi ai config runtime)
    (liii pi agent tools-exec)
  ) ;import
  (export pi-run-entries-parallel)
  (begin

    (define (pi-run-entries-parallel entries emit timeout opt-config)
      (let ((runner (pi-cfg-ref opt-config 'parallel-runner)))
        (if (procedure? runner)
          (run-with-runner runner entries emit timeout opt-config)
          (run-entries-inline entries emit timeout opt-config)
        ) ;if
      ) ;let
    ) ;define

    (define (run-with-runner runner entries emit timeout opt-config)
      (let* ((ready
               (filter (lambda (entry) (eq? (%entry-ref entry 'state) 'ready)) entries)
             ) ;ready
             (results
               (runner ready
                 (lambda (entry)
                   (%exec-opts (%entry-ref entry 'call)
                     (%entry-ref entry 'args)
                     emit
                     timeout
                     opt-config
                     #f
                   ) ;%exec-opts
                 ) ;lambda
                 emit
                 (lambda (entry outcome) (%settle-ready-outcome entry outcome emit opt-config))
                 timeout
               ) ;runner
             ) ;results
            ) ;
        (unless (same-result-count? results ready)
          (error 'pi-runner-protocol-error
            "parallel-runner must return a proper result list with one result per ready entry"
            (length ready)
            results
          ) ;error
        ) ;unless
        (let loop
          ((rest entries) (remaining results) (acc '()))
          (if (null? rest)
            (reverse acc)
            (if (eq? (%entry-ref (car rest) 'state) 'ready)
              (loop (cdr rest) (cdr remaining) (cons (car remaining) acc))
              (loop (cdr rest) remaining (cons (%entry-ref (car rest) 'settled) acc))
            ) ;if
          ) ;if
        ) ;let
      ) ;let*
    ) ;define

    (define (same-result-count? results ready)
      (cond ((null? ready) (null? results))
            ((pair? results) (same-result-count? (cdr results) (cdr ready)))
            (else #f)
      ) ;cond
    ) ;define

    (define (run-entries-inline entries emit timeout opt-config)
      (map
        (lambda (entry)
          (cond
           ((not (eq? (%entry-ref entry 'state) 'ready)) (%entry-ref entry 'settled))
           ((pi-aborted?)
            (%settle-ready-outcome entry (%aborted-outcome entry) emit opt-config)
           ) ;
           (else (%settle-ready-outcome entry
                   (%execute-ready-entry entry emit timeout opt-config #f)
                   emit
                   opt-config
                 ) ;%settle-ready-outcome
           ) ;else
          ) ;cond
        ) ;lambda
        entries
      ) ;map
    ) ;define

  ) ;begin
) ;define-library
