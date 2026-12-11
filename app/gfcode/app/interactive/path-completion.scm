(define-library (gfcode app interactive path-completion)
  (export path-completion-items)
  (import (scheme base)
    (scheme char)
    (liii os)
    (liii path)
    (liii string)
    (liii list)
  ) ;import
  (begin
    (define (item dir prefix name)
      (let ((directory? (path-dir? (path-join dir name)))
            (value (string-append prefix name))
           ) ;
        `((value . ,value)
          (directory? . ,directory?)
          (label . ,(if directory? (string-append value "/") value))
          (description . ""))
      ) ;let
    ) ;define
    (define (item-before? a b)
      (let ((ad (cdr (assoc 'directory? a))) (bd (cdr (assoc 'directory? b))))
        (if (eq? ad bd) (string<? (cdr (assoc 'value a)) (cdr (assoc 'value b))) ad)
      ) ;let
    ) ;define
    (define (path-completion-items cwd home query)
      (let* ((slash (or (string-index-right query #\/) -1))
             (back (if (os-windows?) (or (string-index-right query #\\) -1) -1))
             (cut (+ 1 (max slash back)))
             (prefix (substring query 0 cut))
             (needle (string-downcase (substring query cut)))
             (tilde? (or (string-starts? prefix "~/")
                       (and (os-windows?) (string-starts? prefix "~\\"))
                     ) ;or
             ) ;tilde?
             (dir (if tilde? (path-join home (substring prefix 2)) (path-join cwd prefix)))
             (names
               (guard (err (else '()))
                 (vector->list (listdir (path->string dir)))
               ) ;guard
             ) ;names
             (matches
               (filter (lambda (name) (string-starts? (string-downcase name) needle)) names)
             ) ;matches
            ) ;
        (sort! (map (lambda (name) (item dir prefix name)) matches) item-before?)
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
