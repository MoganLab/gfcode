;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
(define-library (liii pi ai interruptible-http)
  (export pi-stream-post)
  (import (scheme base)
    (liii json)
    (liii http)
    (liii path)
    (liii sys)
    (liii subprocess)
    (liii pi ai abort)
  ) ;import
  (begin
    (define worker-file
      (path->string
        (path-join (path-parent (path (library-file))) "http-worker.scm")
      ) ;path->string
    ) ;define

    (define (%recv proc cb progress)
      (let loop
        ()
        (cond ((not (progress 0 0 0 0)) '())
              ((eq? (process-poll-io proc 20) 'stdout)
               (let* ((s (process-read-line proc)) (frame (and (string? s) (string->json s))))
                 (case (and (vector? frame) (string->symbol (vector-ref frame 0)))
                       ((chunk) (if (cb (vector-ref frame 1)) (loop) '()))
                       ((done)
                        (list (cons 'status-code (vector-ref frame 1))
                          (cons 'reason (vector-ref frame 2))
                          (cons 'text (vector-ref frame 3))
                          (cons 'headers (list (cons "retry-after" (vector-ref frame 4))))
                        ) ;list
                       ) ;
                       ((failed) (error (string->symbol (vector-ref frame 1)) (vector-ref frame 2)))
                       (else (error 'http-client-error "Invalid HTTP worker response"))
                 ) ;case
               ) ;let*
              ) ;
              ((and (not (process-alive? proc)) (process-eof? proc 'stdout))
               (error 'http-client-error "HTTP worker exited without a response")
              ) ;
              (else (loop))
        ) ;cond
      ) ;let
    ) ;define

    (define (%pairs xs)
      (list->vector
        (map (lambda (kv) (vector (car kv) (cdr kv))) xs)
      ) ;list->vector
    ) ;define

    ;; Only interactive requests need an independently cancellable socket.
    ;; The provider decoder, callbacks, retries and session remain in the caller.
    (define* (pi-stream-post url data headers proxy cb progress timeout idle)
      (cond ((pi-aborted?) '())
            ((not (pi-abort-armed?))
             (http-post url
               :data         data
               :headers      headers
               :proxy        proxy
               :stream       #t
               :callback     cb
               :timeout      timeout
               :idle-timeout idle
               :progress     progress
             ) ;http-post
            ) ;
            (else
              (let ((proc
                      (process-spawn (list (executable) worker-file)
                        :input
                        (json->string (vector url data (%pairs headers) (%pairs proxy) timeout idle)
                          :compact #t
                        ) ;json->string
                        :stdout 'pipe
                        :stderr 'discard
                      ) ;process-spawn
                    ) ;proc
                   ) ;
                (dynamic-wind (lambda () #f)
                  (lambda () (%recv proc cb progress))
                  (lambda ()
                    (when (process-alive? proc)
                      (process-kill proc)
                    ) ;when
                    (process-wait proc 500)
                    (process-close proc)
                  ) ;lambda
                ) ;dynamic-wind
              ) ;let
            ) ;else
      ) ;cond
    ) ;define*
  ) ;begin
) ;define-library
