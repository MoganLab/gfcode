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

    (define %min-goldfish-version% "18.11.87")

    (define (%version-number text)
      (let loop
        ((chars (string->list text)) (acc '()))
        (cond
         ((null? chars) (or (string->number (list->string (reverse acc))) 0))
         ((and (char<=? #\0 (car chars)) (char<=? (car chars) #\9))
          (loop (cdr chars) (cons (car chars) acc))
         ) ;
         (else (loop (cdr chars) acc))
        ) ;cond
      ) ;let
    ) ;define

    (define (%version-segments text)
      (let loop
        ((chars (string->list text)) (acc '()) (cur '()))
        (cond
         ((null? chars) (reverse (cons (reverse cur) acc)))
         ((char=? (car chars) #\.) (loop (cdr chars) (cons (reverse cur) acc) '()))
         (else (loop (cdr chars) acc (cons (car chars) cur)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%version-at-least? current required)
      (let loop
        ((cs (%version-segments current)) (rs (%version-segments required)))
        (cond ((null? rs) #t)
              ((null? cs) #f)
              (else
                (let ((c (%version-number (list->string (car cs))))
                      (r (%version-number (list->string (car rs))))
                     ) ;
                  (cond ((> c r) #t)
                        ((< c r) #f)
                        (else (loop (cdr cs) (cdr rs)))
                  ) ;cond
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (%current-goldfish-version)
      (catch #t (lambda () (version)) (lambda _ #f))
    ) ;define

    (when
      (not (%version-at-least? (or (%current-goldfish-version) "") %min-goldfish-version%)
      ) ;not
      (error 'version-error
        (string-append "worker-spawn 需要 Goldfish >= "
          %min-goldfish-version%
          "，当前版本为 "
          (object->string (%current-goldfish-version))
        ) ;string-append
      ) ;error
    ) ;when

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
