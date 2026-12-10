;; Private worker entry point. Credentials and body travel on stdin, not argv.
(import (scheme base) (scheme process-context) (liii http) (liii json))

(define (send! frame)
  (write-string (json->string frame :compact #t))
  (newline)
  (flush-output-port)
) ;define

(define (pairs xs)
  (map (lambda (kv) (cons (vector-ref kv 0) (vector-ref kv 1))) (vector->list xs))
) ;define

(define (request url data headers proxy timeout idle)
  (let* ((r
           (http-post url
             :data         data
             :headers      (pairs headers)
             :proxy        (pairs proxy)
             :timeout      (and (number? timeout) timeout)
             :idle-timeout (and (number? idle) idle)
             :stream       #t
             :callback     (lambda (s) (send! (vector "chunk" s)) #t)
           ) ;http-post
         ) ;r
         (headers (r 'headers))
         (retry (and headers (headers "retry-after")))
        ) ;
    (send! (vector "done"
             (r 'status-code)
             (or (r 'reason) "")
             (or (r 'text) "")
             (or retry "")
           ) ;vector
    ) ;send!
  ) ;let*
) ;define

(catch #t
  (lambda () (apply request (vector->list (string->json (read-line)))))
  (lambda (tag . args)
    (send!
      (vector "failed"
        (symbol->string tag)
        (if (and (pair? args) (string? (car args))) (car args) "HTTP request failed")
      ) ;vector
    ) ;send!
  ) ;lambda
) ;catch
(exit 0)
