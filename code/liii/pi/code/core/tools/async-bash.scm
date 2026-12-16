;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
;;

;; 直接管理 bash/gfsh 子进程。没有额外套 gf 解释器、任务目录或结果文件：
;; 子进程就是被工具执行的命令，abort/超时可立即清理实际进程树。
(define-library (liii pi code core tools async-bash)
  (import (scheme base)
    (scheme time)
    (liii string)
    (liii either)
    (liii os)
    (liii subprocess)
    (liii pi ai abort)
    (liii pi code core tools bash)
  ) ;import
  (export pi-async-bash-start pi-async-bash-poll pi-async-bash-close!
    pi-async-bash-proc
  ) ;export
  (begin

    ;; 每轮最多读取 16 * 64KiB，持续输出也必须返回外层检查退出、abort 和超时。
    (define %OUTPUT-CHUNKS-PER-POLL 16)

    ;; 清理辅助命令不得卡住 abort/超时路径；失败后仍由 process-kill-tree 兜底。
    (define %CLEANUP-COMMAND-TIMEOUT 1)

    (define-record-type <async-bash>
      (%make-async-bash proc cwd timeout gfsh? deadline text last-update
        last-update-ms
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
    ) ;define-record-type

    (define (%now-ms)
      (* 1000.0 (/ (current-jiffy) (jiffies-per-second)))
    ) ;define

    (define (%make-outcome job code on-update)
      (let ((clean (pi-bash-clean-output (async-bash-text job))))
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
                      ) ;pi-bash-format-result
                     ) ;
                    ) ;
          (list 'done text error? clean)
        ) ;let-values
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
            ) ;%make-async-bash
          ) ;let
        ) ;if
      ) ;let-values
    ) ;define

    (define (%kill! job)
      (let ((proc (pi-async-bash-proc job)))
        ;; gfsh 的外部命令可能独立成进程组；process-kill-tree 只清理
        ;; 父进程树。POSIX 上先停父进程并递归停子进程，再杀父树，
        ;; 对齐串行 bash/process 的取消路径。
        (when (and (async-bash-gfsh? job) (not (os-windows?)) (process-alive? proc))
          (%stop-posix-tree! (process-pid proc))
        ) ;when
        (when (process-alive? proc)
          (process-kill-tree proc)
          (process-wait proc 500)
        ) ;when
      ) ;let
    ) ;define

    (define (%stop-posix-tree! pid)
      (let ((id (number->string pid)))
        (run (list "/bin/kill" "-STOP" id)
          :stderr  'discard
          :timeout %CLEANUP-COMMAND-TIMEOUT
        ) ;run
        (let ((children (run-either (list "/usr/bin/pgrep" "-P" id)
                          :stdout  'capture
                          :timeout %CLEANUP-COMMAND-TIMEOUT
                        ) ;run-either
              ) ;children
             ) ;

          (when (either-right? children)
            (for-each
              (lambda (raw)
                (let ((child (string->number (string-trim-both raw))))
                  (when (and child (> child 1))
                    (%stop-posix-tree! child)
                  ) ;when
                ) ;let
              ) ;lambda
              (string-split (to-right children) "\n")
            ) ;for-each
          ) ;when
        ) ;let
        (run (list "/bin/kill" "-KILL" id)
          :stderr  'discard
          :timeout %CLEANUP-COMMAND-TIMEOUT
        ) ;run
      ) ;let
    ) ;define

    (define (%read-output! job on-update)
      (let ((proc (pi-async-bash-proc job)))
        (let loop
          ((remaining %OUTPUT-CHUNKS-PER-POLL))
          (when (> remaining 0)
            (let ((event (process-poll-io proc 0)))
              (when (memq event '(stdout both))
                (let ((chunk (process-read proc)))
                  (when (string? chunk)
                    (%set-async-bash-text! job (string-append (async-bash-text job) chunk))
                    (%send-update job on-update)
                  ) ;when
                ) ;let
                (loop (- remaining 1))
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
               ;; 退出后管道中仍可能有未取走的数据。
               (%read-output! job on-update)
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
