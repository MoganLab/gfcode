;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License

(define-library (liii pi code core tools bash process)
  (export pi-run-command-chunks)
  (import (scheme base)
    (scheme time)
    (liii string)
    (liii subprocess)
    (liii either)
    (liii os)
  ) ;import
  (begin
    ;; gfsh 的每个外部命令都可能另建进程组；只杀根进程组会留下孙进程。
    ;; 先暂停父进程，避免枚举期间再 fork。仅沿实际父子关系向下清理。
    (define (%stop-tree! pid)
      (let ((id (number->string pid)))
        (when (either-right? (run-either (list "/bin/kill" "-STOP" id) :stderr 'capture))
          (let ((children (run-either (list "/usr/bin/pgrep" "-P" id) :stdout 'capture)))
            (when (either-right? children)
              (for-each
                (lambda (s)
                  (let ((n (string->number s)))
                    (when (and n (> n 1))
                      (%stop-tree! n)
                    ) ;when
                  ) ;let
                ) ;lambda
                (string-split (to-right children) "\n")
              ) ;for-each
            ) ;when
          ) ;let
          (run-either (list "/bin/kill" "-KILL" id) :stderr 'capture)
        ) ;when
      ) ;let
    ) ;define

    (define (%poll-chunks proc deadline on-chunk abort?)
      (let loop
        ()
        (cond ((and abort? (abort?)) 'aborted)
              ((and deadline (>= (current-jiffy) deadline)) #f)
              (else
                (let ((ev (process-poll-io proc 25)))
                  (when (memq ev '(stdout both))
                    (let ((s (process-read proc)))
                      (when (string? s)
                        (on-chunk s)
                      ) ;when
                    ) ;let
                  ) ;when
                  (if (and (eq? ev 'eof) (process-poll proc)) (process-poll proc) (loop))
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-run-command-chunks argv cwd timeout on-chunk abort?)
      (if (os-windows?)
        (run-streaming-chunks argv
          :cwd           cwd
          :timeout       timeout
          :on-chunk      on-chunk
          :should-abort? abort?
        ) ;run-streaming-chunks
        (let ((proc (process-spawn argv :cwd cwd :stdin 'null :stdout 'pipe :stderr 'stdout))
              (deadline
                (and timeout (+ (current-jiffy) (* timeout (jiffies-per-second))))
              ) ;deadline
             ) ;
          (dynamic-wind (lambda () #f)
            (lambda () (%poll-chunks proc deadline on-chunk abort?))
            (lambda ()
              (when (process-alive? proc)
                (%stop-tree! (process-pid proc))
                (process-kill-tree proc)
                (process-wait proc 500)
              ) ;when
              (process-close proc)
            ) ;lambda
          ) ;dynamic-wind
        ) ;let
      ) ;if
    ) ;define
  ) ;begin
) ;define-library
