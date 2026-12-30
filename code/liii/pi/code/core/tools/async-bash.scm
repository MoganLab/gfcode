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

    (define %OUTPUT-CHUNKS-PER-POLL 16)

    ;; 主进程退出后的 detached 排空每批配额：chunk 上限与时间上限。
    ;; 持续输出的 detached writer 会让管道一直可读，无限排空会饿死
    ;; deadline/abort 检查；故每批最多 64 块、1000ms，批间返回外层
    ;; 重新检查 abort/deadline，未排完则回 'running 由下一轮 poll 继续。
    (define %DRAIN-MAX-CHUNKS 64)

    (define %DRAIN-MAX-MS 1000.0)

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

    ;; 读取并累积一轮子进程输出。返回 #t 表示仍有更多数据待排空
    ;; （达到 chunk/时间配额或被 abort 中断），#f 表示已自然排空（无
    ;; stdout 事件或 EOF）。detached?（budget=#f，主进程已退出后的
    ;; 排空）下每块读取后检查 abort 与时间预算，避免持续输出的
    ;; detached writer 让排空循环永不返回、饿死外层 deadline/abort。
    ;; 读取单块并累积；返回 'eof（非 stdout 事件或 EOF）、
    ;; 'abort（detached 且已 abort）、'budget（detached 且达时间预算）、
    ;; 'continue（继续循环）。抽出以降低 %read-output! 嵌套深度。
    (define (%drain-step! job on-update proc detached? drain-deadline)
      (let ((event (process-poll-io proc 0)))
        (if (not (memq event '(stdout both)))
          'eof
          (let ((chunk (process-read proc)))
            (if (not (string? chunk))
              'eof
              (begin
                (%append-output! job chunk)
                (%send-update job on-update)
                (cond ((and detached? (pi-aborted?)) 'abort)
                      ((and detached? (>= (%now-ms) drain-deadline)) 'budget)
                      (else 'continue)
                ) ;cond
              ) ;begin
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%read-output! job on-update . budget-arg)
      (let* ((arg (if (null? budget-arg) %OUTPUT-CHUNKS-PER-POLL (car budget-arg)))
             (detached? (eq? arg #f))
             (budget (if detached? %DRAIN-MAX-CHUNKS arg))
             (proc (pi-async-bash-proc job))
             (drain-deadline (and detached? (+ (%now-ms) %DRAIN-MAX-MS)))
            ) ;
        (let loop
          ((remaining budget))
          (if (<= remaining 0)
            #t
            (case (%drain-step! job on-update proc detached? drain-deadline)
                  ((continue) (loop (- remaining 1)))
                  ((abort budget) #t)
                  (else #f)
            ) ;case
          ) ;if
        ) ;let
      ) ;let*
    ) ;define

    (define (pi-async-bash-poll job on-update)
      (%read-output! job on-update)
      (let ((code (process-poll (pi-async-bash-proc job))))
        (cond
         ((number? code)
          ;; 主进程已退出：分批排空 detached 输出。已自然排空则
          ;; 落定真实退出码（即使此后 abort 已 arm，也不追溯改写
          ;; 已完成的结果）；仍有数据则交回外层重检 abort/deadline，
          ;; 持续输出的 detached writer 最终由 deadline 超时落定。
          (let ((more? (%read-output! job on-update #f)))
            (cond ((not more?) (%make-outcome job code on-update))
                  ((pi-aborted?) (%kill! job) (%make-outcome job -2 on-update))
                  ((>= (current-jiffy) (async-bash-deadline job))
                   (%kill! job)
                   (%make-outcome job -1 on-update)
                  ) ;
                  (else 'running)
            ) ;cond
          ) ;let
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
