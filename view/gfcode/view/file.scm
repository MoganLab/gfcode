;; Copyright (C) 2026 The Goldfish Scheme Authors. MIT License.
(define-library (gfcode view file)
  (export read-view-file view-file-readable? view-file-binary?
    markdown-filename? definition-for-file highlight-file-layout
  ) ;export
  (import (scheme base)
    (only (liii list) append-map)
    (only (liii string) string-ends? string-remove-suffix string-split)
    (only (liii path) path-file? path-read-text path-read-bytes)
    (only (liii tui text-width) wrap-text)
    (only (liii pi code utils shell) sanitize-display-text)
    (only (liii highlight definition) load-definition-for-file)
    (only (liii highlight highlighter) initial-highlight-state)
    (only (liii highlight tui-render) highlight-line-to-ansi)
    (only (liii highlight theme) default-breeze-dark-theme)
  ) ;import
  (begin
    (define (binary-bytes? bv len sample)
      (let loop
        ((i 0) (n 0))
        (if (or (>= i len) (>= n sample))
          #f
          (if (= (bytevector-u8-ref bv i) 0) #t (loop (+ i 1) (+ n 1)))
        ) ;if
      ) ;let
    ) ;define

    (define (view-file-binary? path)
      (let ((bv (path-read-bytes path)))
        (binary-bytes? bv (bytevector-length bv) 8192)
      ) ;let
    ) ;define

    (define (view-file-readable? path)
      (and (path-file? path) (not (view-file-binary? path)))
    ) ;define

    (define (read-view-file path)
      (cond
       ((not (path-file? path))
        (values #f (string-append "cannot read file: " (sanitize-display-text path)))
       ) ;
       ((view-file-binary? path)
        (values #f
          (string-append "binary file not supported: " (sanitize-display-text path))
        ) ;values
       ) ;
       (else
         (guard
           (e
            ((file-error? e)
             (values #f (string-append "cannot read file: " (sanitize-display-text path)))
            ) ;
            (else (values #f "read error"))
           ) ;e
           (let ((text (path-read-text path)))
             (values (sanitize-display-text text) #f)
           ) ;let
         ) ;guard
       ) ;else
      ) ;cond
    ) ;define

    (define (markdown-filename? filename)
      (or (string-ends? filename ".md")
        (string-ends? filename ".markdown")
        (string-ends? filename ".mmd")
        (string-ends? filename ".MD")
        (string-ends? filename ".MARKDOWN")
        (string-ends? filename ".MMD")
      ) ;or
    ) ;define

    (define (definition-for-file filename)
      (and (not (markdown-filename? filename))
        (catch #t (lambda () (load-definition-for-file filename)) (lambda args #f))
      ) ;and
    ) ;define

    (define (wrapped-layout lines)
      (lambda (width) (append-map (lambda (line) (wrap-text line width)) lines))
    ) ;define

    (define (highlight-file-layout lines def theme)
      (if (not def)
        (wrapped-layout (map sanitize-display-text lines))
        (catch #t
          (lambda ()
            (let loop
              ((rest lines) (state (initial-highlight-state def)) (out '()))
              (if (null? rest)
                (wrapped-layout (reverse out))
                (let ((line (sanitize-display-text (car rest))))
                  (let-values (((rendered next) (highlight-line-to-ansi line state def theme)))
                    (loop (cdr rest) next (cons rendered out))
                  ) ;let-values
                ) ;let
              ) ;if
            ) ;let
          ) ;lambda
          (lambda args (wrapped-layout (map sanitize-display-text lines)))
        ) ;catch
      ) ;if
    ) ;define
  ) ;begin
) ;define-library
