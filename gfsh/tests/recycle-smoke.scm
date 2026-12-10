;; Dedicated disposable desktop-runner test (not part of the container suite).
(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii path)
  (liii uuid)
  (liii unicode)
  (liii tempfile)
  (liii gfsh builtin rm)
  (liii gfsh eval)
  (liii subprocess run)
  (only (liii string) string-split)
  (srfi srfi-13)
) ;import
(check-set-mode! 'report-failed)

(define (join base name)
  (path->string (path-join base name))
) ;define

(define (windows-entry source)
  (let-values (((out err code)
                (%run-values '("whoami.exe" "/user" "/fo" "csv" "/nh") :timeout 10)
               ) ;
              ) ;
    (let* ((sid (list-ref (string-split out #\") 3))
           (bin
             (join (string-append (path-drive (path source)) "\\$Recycle.Bin") sid)
           ) ;bin
          ) ;
      (let loop
        ((names (vector->list (listdir bin))))
        (and (pair? names)
          (let ((name (car names)))
            (if
              (and (string-prefix? "$I" name)
                (let ((b (path-read-bytes (join bin name))))
                  (and (> (bytevector-length b) 30)
                    (= 2 (bytevector-u8-ref b 0))
                    (equal? (bytevector-copy b 28 (- (bytevector-length b) 2))
                      (utf8->utf16le (string->utf8 source))
                    ) ;equal?
                  ) ;and
                ) ;let
              ) ;and
              (join bin (string-append "$R" (substring name 2)))
              (loop (cdr names))
            ) ;if
          ) ;let
        ) ;and
      ) ;let
    ) ;let*
  ) ;let-values
) ;define
(with-temp-dir
  (lambda (dir)
    (let* ((name (string-append "gfsh-1372-" (uuid4) ".txt")) (source (join dir name)))
      (when (os-linux?)
        (putenv "XDG_DATA_HOME" dir)
      ) ;when
      (path-write-text source name)
      (check (sh-stem-eval (list 'rm "--" source)) => 0)
      (check (file-exists? source) => #f)
      (let ((found
              (cond ((os-linux?) (join (join dir "Trash/files") name))
                    ((os-windows?) (windows-entry source))
                    (else (join (getenv "HOME") (string-append ".Trash/" name)))
              ) ;cond
            ) ;found
           ) ;
        (check (and found (path-read-text found)) => name)
      ) ;let
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
