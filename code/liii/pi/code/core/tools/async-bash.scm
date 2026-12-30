;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
;;

(define-library (liii pi code core tools async-bash)
  (import (scheme base)
    (scheme time)
    (only (liii os) os-windows?)
    (liii string)
    (liii subprocess)
    (liii pi ai abort)
    (liii pi code core tools bash)
    (liii pi code core tools truncate)
  ) ;import
  (export pi-async-bash-start pi-async-bash-poll pi-async-bash-close!
    pi-async-bash-proc async-bash?
  ) ;export
  (begin

    (define %OUTPUT-CHUNKS-PER-POLL 16)

    (define %DRAIN-MAX-CHUNKS 64)

    (define %DRAIN-MAX-MS 1000.0)

    (define %OUTPUT-TAIL-CHARS (* 100 1024))

    (define-record-type <async-bash>
      (%make-async-bash proc cwd timeout gfsh? deadline text last-update
        last-update-ms total-bytes total-lines
      ) ;%make-async-bash
      async-bash?
      (proc pi-async-bash-proc)
      (cwd async-bash-cwd)
      (timeout async-bash-timeout)
      (gfsh? async-bash-gfsh?)
      (deadline async-bash-deadline)
      (text async-bash-text %set-async-bash-text!)
      (last-update async-bash-last-update %set-async-bash-last-update!)
      (last-update-ms async-bash-last-update-ms %set-async-bash-last-update-ms!)
      (total-bytes async-bash-total-bytes %set-async-bash-total-bytes!)
      (total-lines async-bash-total-lines %set-async-bash-total-lines!)
    ) ;define-record-type

    (define (%now-ms)
      (* 1000.0 (/ (current-jiffy) (jiffies-per-second)))
    ) ;define

    (define (%make-outcome job code on-update)
      (let ((clean (pi-bash-clean-output (async-bash-text job))))
        (let ((total-lines (async-bash-total-lines job)))
          (when
            (and (> (string-length (async-bash-text job)) 0)
              (not (string-ends? (async-bash-text job) "\n"))
            ) ;and
            (set! total-lines (+ total-lines 1))
          ) ;when
          (when (not (string=? (async-bash-text job) (async-bash-last-update job)))
            (when (procedure? on-update)
              (on-update clean)
            ) ;when
            (%set-async-bash-last-update! job (async-bash-text job))
          ) ;when
          (let-values (((text error?)
                        (pi-bash-format-result clean
                          code
                          (async-bash-timeout job)
                          (async-bash-gfsh? job)
                          total-lines
                        ) ;pi-bash-format-result
                       ) ;
                      ) ;
            (list 'done text error? clean)
          ) ;let-values
        ) ;let
      ) ;let
    ) ;define

    (define (%send-update job on-update)
      (when (procedure? on-update)
        (let ((now (%now-ms)))
          (when
            (and (not (string=? (async-bash-text job) (async-bash-last-update job)))
              (>= (- now (async-bash-last-update-ms job)) 100)
            ) ;and
            (on-update (pi-bash-clean-output (async-bash-text job)))
            (%set-async-bash-last-update! job (async-bash-text job))
            (%set-async-bash-last-update-ms! job now)
          ) ;when
        ) ;let
      ) ;when
    ) ;define

    (define (pi-async-bash-start args default-timeout cwd gfsh?)
      (let-values (((argv timeout immediate-error) (pi-bash-prepare args default-timeout gfsh?)))
        (if immediate-error
          (list 'immediate immediate-error)
          (let ((proc (process-spawn argv :cwd cwd :stdin 'null :stdout 'pipe :stderr 'stdout))
               ) ;
            (%make-async-bash proc
              cwd
              timeout
              gfsh?
              (+ (current-jiffy) (* timeout (jiffies-per-second)))
              ""
              ""
              0
              0
              0
            ) ;%make-async-bash
          ) ;let
        ) ;if
      ) ;let-values
    ) ;define

    (define (%kill-writers! proc)
      (let ((pgid (process-pid proc)))
        (when (and (not (os-windows?)) (> pgid 1))
          (run-either (list "/bin/sh" "-c" "kill -KILL \"-$1\"" "sh" (number->string pgid))
            :timeout 1
            :stderr  'discard
          ) ;run-either
        ) ;when
      ) ;let
    ) ;define

    (define (%kill! job)
      (let ((proc (pi-async-bash-proc job)))
        (when (process-alive? proc)
          (process-kill-tree proc :timeout 0)
          (process-wait proc 500)
        ) ;when
      ) ;let
    ) ;define

    (define (%append-output! job chunk)
      (let* ((merged (string-append (async-bash-text job) chunk))
             (len (string-length merged))
            ) ;
        (%set-async-bash-text! job
          (if (> len %OUTPUT-TAIL-CHARS)
            (substring merged (- len %OUTPUT-TAIL-CHARS) len)
            merged
          ) ;if
        ) ;%set-async-bash-text!
        (%set-async-bash-total-bytes! job
          (+ (async-bash-total-bytes job) (pi-byte-length chunk))
        ) ;%set-async-bash-total-bytes!
        (%set-async-bash-total-lines! job
          (+ (async-bash-total-lines job) (string-count chunk #\newline))
        ) ;%set-async-bash-total-lines!
      ) ;let*
    ) ;define

    (define (%output-ready? proc)
      (memq (process-poll-io proc 0) '(stdout both))
    ) ;define

    (define (%read-output! job on-update draining?)
      (let ((proc (pi-async-bash-proc job))
            (limit (and draining? (+ (%now-ms) %DRAIN-MAX-MS)))
           ) ;
        (let loop
          ((remaining (if draining? %DRAIN-MAX-CHUNKS %OUTPUT-CHUNKS-PER-POLL)))
          (let ((chunk (and (%output-ready? proc) (process-read proc))))
            (cond ((not (string? chunk)) #f)
                  (else (%append-output! job chunk)
                    (%send-update job on-update)
                    (if
                      (or (= remaining 1) (and draining? (or (pi-aborted?) (>= (%now-ms) limit))))
                      (and draining? (%output-ready? proc))
                      (loop (- remaining 1))
                    ) ;if
                  ) ;else
            ) ;cond
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (pi-async-bash-poll job on-update)
      (%read-output! job on-update #f)
      (let* ((proc (pi-async-bash-proc job))
             (code (process-poll proc))
             (exited? (number? code))
            ) ;
        (define (stop! reason)
          (if exited? (%kill-writers! proc) (%kill! job))
          (%make-outcome job reason on-update)
        ) ;define
        (cond
         ((and exited? (not (%read-output! job on-update #t)))
          (%make-outcome job code on-update)
         ) ;
         ((pi-aborted?) (stop! -2))
         ((>= (current-jiffy) (async-bash-deadline job)) (stop! -1))
         (else 'running)
        ) ;cond
      ) ;let*
    ) ;define

    (define (%cleanup-safe! thunk)
      (catch #t thunk (lambda args #f))
    ) ;define

    (define (pi-async-bash-close! job)
      (when (async-bash? job)
        (%cleanup-safe! (lambda () (%kill! job)))
        (%cleanup-safe! (lambda () (process-close (pi-async-bash-proc job))))
      ) ;when
    ) ;define

  ) ;begin
) ;define-library
