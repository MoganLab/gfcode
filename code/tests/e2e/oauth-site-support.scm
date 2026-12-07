;; Isolate fixture processes and close every pipe, including on timeouts.
(import (scheme base) (liii path) (liii sys) (liii subprocess))

(define test-root
  (path->string
    (path-resolve (path (if (file-exists? "gfproject.json") "." "..")))
  ) ;path->string
) ;define

(define (fixture name)
  (path->string (path-join test-root "code/tests/e2e" name))
) ;define

(define (stop-child p)
  (unless (process-poll p)
    (process-kill p)
    (process-wait p 2000)
  ) ;unless
  (process-close p)
) ;define

(define (with-site mode use!)
  (let ((p (process-spawn (list (executable) (fixture "oauth-site-stub.scm") mode)
             :cwd    test-root
             :stdout 'pipe
           ) ;process-spawn
        ) ;p
       ) ;
    (dynamic-wind (lambda () #f)
      (lambda ()
        (let ((port (process-read-line p)))
          (unless (and (string? port) (string->number port))
            (error "OAuth fixture startup failed")
          ) ;unless
          (use! (string-append "http://127.0.0.1:" port))
        ) ;let
      ) ;lambda
      (lambda () (stop-child p))
    ) ;dynamic-wind
  ) ;let
) ;define
