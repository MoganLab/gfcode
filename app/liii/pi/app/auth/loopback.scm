;; Main interpreter owns stdin. A closed parent pipe must interrupt accept/read.
(import (scheme base) (scheme process-context) (liii go) (liii sys) (liii path))

(define server-file
  (path->string
    (path-join (path-parent (path (library-file))) "loopback-server.scm")
  ) ;path->string
) ;define

(define (run-server file state timer)
  (catch #t
    (lambda () (load file) ((eval 'serve (rootlet)) state timer))
    (lambda args (emergency-exit 1))
  ) ;catch
) ;define

(define (watch-reads ch)
  (let loop
    ()
    ;; Both workers are long-lived. An untimed receive can run the server
    ;; on this watchdog's own stack and never resume until the login exits.
    (when (chan-recv! ch 1000 #f)
      (unless (chan-recv! ch 2000 #f)
        (emergency-exit 1)
      ) ;unless
    ) ;when
    (loop)
  ) ;let
) ;define

(define states (make-chan 1))

(define timer (make-chan 1))
(go (watch-reads timer))
(go (run-server server-file states timer))
(let ((state (read-line)))
  (when (string? state)
    (chan-send! states state)
    (read-char)
  ) ;when
  (emergency-exit 1)
) ;let
