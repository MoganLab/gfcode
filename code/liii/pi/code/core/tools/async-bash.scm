;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
;;

(define-library (liii pi code core tools async-bash)
  (import (scheme base)
    (scheme time)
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

    ;; 每轮最多读取 16 * 64KiB，持续输出也必须返回外层检查退出、abort 和超时。
    (define %OUTPUT-CHUNKS-PER-POLL 16)

    ;; 读空哨兵：用唯一对象区分「未传预算」与「显式传 #f（不限预算）」。
    (define %default-budget (list 'default))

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
        ;; 较早的行可能已从尾窗丢弃，截断提示采用流式累计的总行数。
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

    (define (%kill! job)
      (let ((proc (pi-async-bash-proc job)))
        ;; abort/超时语义：无优雅期立即强杀整组（POSIX 进程组广播 /
        ;; Windows Job Object，平台差异由 subprocess 库承担）。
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

    ;; budget 为每轮最多读取的真实数据块数；#f 表示不限，读到 EOF 为止。
    ;; EOF 不消耗预算，避免空轮询烧光配额后丢弃管道内剩余数据。
    (define (%read-output! job on-update . budget-arg)
      (let ((budget (if (null? budget-arg) %OUTPUT-CHUNKS-PER-POLL (car budget-arg)))
            (proc (pi-async-bash-proc job))
           ) ;
        (let loop
          ((remaining budget))
          (when (or (not remaining) (> remaining 0))
            (let ((event (process-poll-io proc 0)))
              (when (memq event '(stdout both))
                (let ((chunk (process-read proc)))
                  (when (string? chunk)
                    (%append-output! job chunk)
                    (%send-update job on-update)
                    (loop (and remaining (- remaining 1)))
                  ) ;when
                ) ;let
              ) ;when
            ) ;let
          ) ;when
        ) ;let
      ) ;let
    ) ;define

    ;; 返回 'running 或 (done text is-error? clean-text)。
    (define (pi-async-bash-poll job on-update)
      (%read-output! job on-update)
      (let ((code (process-poll (pi-async-bash-proc job))))
        (cond ((number? code)
               ;; 进程已退出：优先以真实退出码落定，避免被在此之后
               ;; 到达的 abort 信号或已过期的 deadline 误判为中止/超时。
               ;; 退出后管道中仍可能有未取走的数据：不限预算排空到
               ;; EOF（read 非阻塞，管道读尽即停），保证快速退出的
               ;; 大量输出不被 16 块配额截断丢弃。
               (%read-output! job on-update #f)
               (%make-outcome job code on-update)
              ) ;
              ((pi-aborted?) (%kill! job) (%make-outcome job -2 on-update))
              ((>= (current-jiffy) (async-bash-deadline job))
               (%kill! job)
               (%make-outcome job -1 on-update)
              ) ;
              (else 'running)
        ) ;cond
      ) ;let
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
