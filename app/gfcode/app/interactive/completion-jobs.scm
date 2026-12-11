(define-library (gfcode app interactive completion-jobs)
  (export make-completion-jobs)
  (import (scheme base) (liii go) (liii date-time))
  (begin
    ;; The worker receives data, never an editor, menu or application record.
    (define (worker req stop)
      (eval '(import (liii path)
               (liii go)
               (gfcode app interactive at-file-search)
               (gfcode app interactive path-completion))
        (rootlet)
      ) ;eval
      (let* ((ctx (cdr (assoc 'context req)))
             (cwd (cdr (assoc 'cwd req)))
             (query (caddr ctx))
            ) ;
        (if (eq? (car ctx) 'at-file)
          (at-file-search cwd query :cancelled? (lambda () (chan-closed? stop)))
          (cons 'items (path-completion-items cwd (path-home) query))
        ) ;if
      ) ;let*
    ) ;define
    (define (launch-worker id req)
      (let ((stop (make-chan 1)) (result (make-chan 1)) (done #f))
        (go-apply/source (procedure-source worker) (rootlet) (list req stop) result)
        (lambda (op)
          (case op
           ((cancel) (chan-close! stop))
           ((poll)
            (let ((r (chan-try-recv! result #f)))
              (and r
                (begin
                  (set! done #t)
                  (if (and (pair? r) (eq? (car r) 'ok)) (cadr r) '(error))
                ) ;begin
              ) ;and
            ) ;let
           ) ;
           ((close)
            (chan-close! stop)
            (unless done
              (chan-recv! result 500 #f)
            ) ;unless
            (chan-close! result)
           ) ;
          ) ;case
        ) ;lambda
      ) ;let
    ) ;define
    (define* (make-completion-jobs (clock current-monotonic-millis) (launch launch-worker))
      (let ((serial 0)
            (pending #f)
            (due 0)
            (active #f)
            (active-id 0)
            (deadline 0)
            (closed #f)
            (warned #f)
           ) ;
        (define (cancel!)
          (when (and active (= active-id serial))
            (active 'cancel)
          ) ;when
          (set! serial (+ 1 serial))
          (set! pending #f)
        ) ;define
        (define (start!)
          (when (and pending (not active) (>= (clock) due))
            (set! active-id serial)
            (set! deadline (+ (clock) 5000))
            (set! active (launch serial pending))
            (set! pending #f)
          ) ;when
        ) ;define
        (define (poll!)
          (start!)
          (cond ((not active) #f)
                ((and (= active-id serial) (>= (clock) deadline))
                 (cancel!)
                 (cons active-id '(timeout))
                ) ;
                ((active 'poll)
                 =>
                 (lambda (result)
                   (active 'close)
                   (set! active #f)
                   (and (= serial active-id) (cons active-id result))
                 ) ;lambda
                ) ;
                (else #f)
          ) ;cond
        ) ;define
        (lambda (op . args)
          (case op
           ((request)
            (and (not closed)
              (begin
                (cancel!)
                (set! pending (car args))
                (set! due (+ (clock) (if (eq? (cdr (assoc 'reason pending)) 'natural) 20 0)))
                serial
              ) ;begin
            ) ;and
           ) ;
           ((cancel) (cancel!))
           ((poll) (poll!))
           ((delay) (if (and pending (not active)) (max 0 (- due (clock))) +inf.0))
           ((current?) (= serial (car args)))
           ((warn?) (and (not warned) (begin (set! warned #t) #t)))
           ((close)
            (set! closed #t)
            (cancel!)
            (when active
              (active 'close)
              (set! active #f)
            ) ;when
           ) ;
          ) ;case
        ) ;lambda
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
