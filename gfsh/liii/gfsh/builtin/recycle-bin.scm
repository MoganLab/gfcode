;; Windows Vista+ Recycle Bin pairs $R payloads with $I original-path records.
;; Only use an existing per-user bin on the same local volume. No Shell delete
;; APIs: an unsupported volume or refused rename cannot become a hard delete.
(define-library (liii gfsh builtin recycle-bin)
  (import (scheme base)
    (scheme char)
    (scheme file)
    (scheme time)
    (srfi srfi-13)
    (liii os)
    (liii path)
    (liii path stat)
    (liii unicode)
    (liii uuid)
    (liii subprocess run)
    (liii tempfile)
    (only (liii string) string-split)
  ) ;import
  (export windows-recycle)
  (begin
    (define (current-sid)
      (let-values (((out err code)
                    (%run-values
                      (list (path->string (path-join (getenv "SystemRoot") "System32" "whoami.exe"))
                        "/user"
                        "/fo"
                        "csv"
                        "/nh"
                      ) ;list
                      :timeout 10
                    ) ;%run-values
                   ) ;
                  ) ;
        (let* ((fields (string-split out #\")) (sid (find-sid fields)))
          (if (and (zero? code) sid) sid (error "cannot identify Recycle Bin owner"))
        ) ;let*
      ) ;let-values
    ) ;define
    (define (find-sid fields)
      (cond ((null? fields) #f)
            ((and (string-prefix? "S-1-" (car fields))
               (string-every (lambda (c) (or (char-numeric? c) (char=? c #\-)))
                 (substring (car fields) 2)
               ) ;string-every
             ) ;and
             (car fields)
            ) ;
            (else (find-sid (cdr fields)))
      ) ;cond
    ) ;define
    (define (le n width)
      (let ((b (make-bytevector width)))
        (do ((i 0 (+ 1 i)) (n n (quotient n 256)))
          ((= i width) b)
          (bytevector-u8-set! b i (modulo n 256))
        ) ;do
      ) ;let
    ) ;define
    (define (metadata p size)
      (let* ((name (bytevector-append (utf8->utf16le (string->utf8 p)) (bytevector 0 0)))
             (ticks
               (* 10000000 (+ 11644473600 (exact (floor (current-second)))))
             ) ;ticks
            ) ;
        (bytevector-append (le 2 8)
          (le size 8)
          (le ticks 8)
          (le (quotient (bytevector-length name) 2) 4)
          name
        ) ;bytevector-append
      ) ;let*
    ) ;define
    (define (bin-directory p)
      (let* ((drive (path-drive (path p)))
             (root (string-append drive "\\$Recycle.Bin"))
             (bin (path->string (path-join root (current-sid))))
            ) ;
        (unless
          (and (= (string-length drive) 2)
            (char-alphabetic? (string-ref drive 0))
            (not (string-index (substring p 2) #\:))
            (not (string-contains (string-downcase p) "\\$recycle.bin"))
            (path-stat-dir? (path-stat root))
            (path-stat-dir? (path-stat bin))
          ) ;and
          (error "no safe existing local Recycle Bin")
        ) ;unless
        bin
      ) ;let*
    ) ;define
    (define (windows-recycle p st)
      (let* ((bin (bin-directory p))
             (id (string-append (uuid4) (path-suffix (path p))))
             (info (path->string (path-join bin (string-append "$I" id))))
             (item (path->string (path-join bin (string-append "$R" id))))
            ) ;
        (let-values (((port tmp) (make-temp-file "gfsh-" ".tmp" bin)))
          (dynamic-wind (lambda () #t)
            (lambda ()
              (close-output-port port)
              (path-write-bytes tmp (metadata p (path-stat-size st)))
              (unless (rename tmp info)
                (error "cannot publish Recycle Bin metadata")
              ) ;unless
              ;; g_rename does not pre-test existence by following the final link.
              (if (g_rename p item)
                0
                (begin
                  (delete-file info)
                  (error "Recycle Bin rename refused")
                ) ;begin
              ) ;if
            ) ;lambda
            (lambda ()
              (when (output-port-open? port)
                (close-output-port port)
              ) ;when
              (when (file-exists? tmp)
                (delete-file tmp)
              ) ;when
            ) ;lambda
          ) ;dynamic-wind
        ) ;let-values
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
