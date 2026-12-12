;; Standalone gf helper. stdout is a private protocol: bound port, then code.
(import (scheme base)
  (scheme char)
  (scheme process-context)
  (liii net)
  (liii go)
  (liii string)
  (liii uri record)
) ;import

(define (reply! conn ok?)
  (catch #t
    (lambda ()
      (net-conn-write conn
        (string-append "HTTP/1.1 "
          (if ok? "200 OK" "400 Bad Request")
          "\r\nCache-Control: no-store\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"
        ) ;string-append
      ) ;net-conn-write
    ) ;lambda
    (lambda args #f)
  ) ;catch
) ;define

(define (read-head conn)
  (let loop
    ((head ""))
    (let ((end (string-position "\r\n\r\n" head)))
      (cond (end (substring head 0 end))
            ((>= (string-length head) 8192) #f)
            (else
              (let ((chunk (net-conn-read conn (min 256 (- 8192 (string-length head))))))
                (and (bytevector? chunk)
                  (> (bytevector-length chunk) 0)
                  (let ((text (utf8->string chunk)))
                    (and (= (string-length text) (bytevector-length chunk))
                      (loop (string-append head text))
                    ) ;and
                  ) ;let
                ) ;and
              ) ;let
            ) ;else
      ) ;cond
    ) ;let
  ) ;let
) ;define

(define (query-fields query)
  (let loop
    ((rest (string-split query "&")) (fields '()))
    (if (null? rest)
      fields
      (let* ((item (car rest))
             (split (string-position "=" item))
             (key (and split (uri-decode (substring item 0 split))))
            ) ;
        (and key
          (not (assoc key fields))
          (< (length fields) 32)
          (loop (cdr rest)
            (cons
              (cons key (uri-decode (substring item (+ split 1))))
              fields
            ) ;cons
          ) ;loop
        ) ;and
      ) ;let*
    ) ;if
  ) ;let
) ;define

(define (valid-host? headers addr)
  (let loop
    ((rest headers) (seen? #f))
    (if (null? rest)
      seen?
      (let* ((line (car rest)) (colon (string-position ":" line)))
        (and colon
          (> colon 0)
          (not (char-whitespace? (string-ref line 0)))
          (if (string-ci=? (substring line 0 colon) "host")
            (and (not seen?)
              (equal? addr (string-trim-both (substring line (+ colon 1))))
              (loop (cdr rest) #t)
            ) ;and
            (loop (cdr rest) seen?)
          ) ;if
        ) ;and
      ) ;let*
    ) ;if
  ) ;let
) ;define

(define (result fields state)
  (let ((s (assoc "state" fields)) (c (assoc "code" fields)))
    (and s
      (equal? state (cdr s))
      (cond ((assoc "error" fields) 'denied)
            ((and c
               (<= 1 (string-length (cdr c)) 2048)
               (string-every (lambda (ch) (<= 33 (char->integer ch) 126)) (cdr c))
             ) ;and
             (cdr c)
            ) ;
            (else #f)
      ) ;cond
    ) ;and
  ) ;let
) ;define

(define (callback conn addr state)
  (let* ((head (read-head conn))
         (lines (and head (string-split head "\r\n")))
         (req (and (pair? lines) (string-split (car lines) " ")))
        ) ;
    (and req
      (= (length req) 3)
      (equal? (car req) "GET")
      (member (caddr req) '("HTTP/1.1" "HTTP/1.0"))
      (string-starts? (cadr req) "/callback?")
      (valid-host? (cdr lines) addr)
      (let ((fields (query-fields (substring (cadr req) 10))))
        (and fields (result fields state))
      ) ;let
    ) ;and
  ) ;let*
) ;define


(define (serve state-chan timer)
  (let ((ln (net-listen 'tcp "127.0.0.1:0")))
    (display (net-listener-port ln))
    (newline)
    (flush-output-port)
    (let ((state (chan-recv! state-chan)))
      (unless (string? state)
        (emergency-exit 1)
      ) ;unless

      (let loop
        ()
        (let ((value
                (let ((conn (net-accept ln)))
                  (chan-send! timer #t)
                  (let ((r
                          (catch #t
                            (lambda () (callback conn (net-listener-addr ln) state))
                            (lambda args #f)
                          ) ;catch
                        ) ;r
                       ) ;
                    (reply! conn r)
                    (net-conn-close conn)
                    (chan-send! timer #t)
                    r
                  ) ;let
                ) ;let
              ) ;value
             ) ;
          (cond ((string? value)
                 (display value)
                 (newline)
                 (flush-output-port)
                 (emergency-exit 0)
                ) ;
                ((eq? value 'denied) (emergency-exit 3))
                (else (loop))
          ) ;cond
        ) ;let
      ) ;let
    ) ;let
  ) ;let
) ;define
