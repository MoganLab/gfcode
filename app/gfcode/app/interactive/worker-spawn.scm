;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; worker 启动层：使用 spawn-task/source 启动后台 worker，
;; 前导 import 失败会回传 (error tag args) 结果信封。
;; 在 TUI 主线程轮询已完成结果：成功结果移除记录，error 结果写入 pi 日志，
;; 长期运行的 worker 不会被等待或阻塞。
(define-library (gfcode app interactive worker-spawn)
  (import (scheme base) (liii go) (liii string) (liii error) (liii pi ai log))
  (export %pi-worker-spawn! pi-worker-spawn-poll-errors!)
  (begin

    (define *worker-spawn-results* '())

    (define (%pi-worker-spawn! name fn . args)
      (let ((result-ch (make-chan 1)))
        (set! *worker-spawn-results*
          (append *worker-spawn-results* (list (cons name result-ch)))
        ) ;set!
        (spawn-task/source (procedure-source fn) (rootlet) args result-ch)
      ) ;let
    ) ;define

    (define (%worker-spawn-error-text tag args)
      (catch #t
        (lambda () (catch-error->string tag args))
        (lambda _ (object->string (cons tag args)))
      ) ;catch
    ) ;define

    (define (%worker-spawn-error-envelope? result)
      (catch #t
        (lambda () (and (task-result-error? result) (= (length result) 3)))
        (lambda _ #f)
      ) ;catch
    ) ;define

    (define (%log-worker-spawn-error! name result)
      (catch #t
        (lambda ()
          (let* ((envelope? (%worker-spawn-error-envelope? result))
                 (tag (if envelope? (task-result-error-tag result) 'unknown-error))
                 (args (if envelope? (task-result-error-args result) '()))
                ) ;
            (pi-log-error! (string-append "worker-error name="
                             name
                             " type="
                             (object->string tag)
                             " "
                             (%worker-spawn-error-text tag args)
                           ) ;string-append
            ) ;pi-log-error!
          ) ;let*
        ) ;lambda
        (lambda _ #f)
      ) ;catch
    ) ;define

    (define (pi-worker-spawn-poll-errors!)
      (let loop
        ((pending *worker-spawn-results*) (running '()))
        (if (null? pending)
          (set! *worker-spawn-results* (reverse running))
          (let* ((entry (car pending))
                 (name (car entry))
                 (result (chan-try-recv! (cdr entry) #f))
                ) ;
            (cond ((not result) (loop (cdr pending) (cons entry running)))
                  ((task-result-error? result)
                   (%log-worker-spawn-error! name result)
                   (loop (cdr pending) running)
                  ) ;
                  (else (loop (cdr pending) running))
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
